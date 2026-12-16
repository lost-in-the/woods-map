# frozen_string_literal: true

module WoodsMap
  # A read-only view over Woods' schema 1 range report (W-12, D-1): the tabs of
  # the impact page in range mode, built only from the string-keyed evidence
  # `Woods::Impact::Report` returned. Nothing here diffs, propagates or
  # derives; counts are the report's records, unknowns stay unknowns.
  #
  # A record belongs to its endpoint's generation. It links into the map only
  # when that generation is the one this request pinned (D-1's "historical
  # identities have no current-source links" for every other generation).
  class RangeReport
    # One emphasised unit for the graph canvas: changed (distance 0) or reached.
    Emphasis = Struct.new(:identifier, :type, :distance, keyword_init: true)

    LENSES = %w[overview changed risks flows tests graph unknown].freeze
    # Records per page of the Changed lens's long lists.
    PAGE = { 'changed' => 200, 'affected' => 300 }.freeze

    # @param data [Hash] the unchanged report (`WoodsMap::ImpactRange#data`)
    # @param repository [WoodsMap::Repository] the pinned current generation
    # @param focus [Array<String>] identifiers the focus URL selects
    # @param focus_type [String, nil] the unit type the focus URL names, so an identifier shared by two
    #   types selects one of them; nil selects every type
    def initialize(data, repository:, focus: [], focus_type: nil)
      @data = data
      @repository = repository
      @focus = Array(focus).map(&:to_s).reject(&:empty?)
      @focus_type = focus_type.to_s.presence
    end

    attr_reader :data, :focus, :focus_type

    # @return [Integer, nil]
    def from_generation
      @data.dig('range', 'from', 'generation')
    end

    # @return [Integer, nil]
    def to_generation
      @data.dig('range', 'to', 'generation')
    end

    # @param side [String] "from" or "to"
    # @return [String, nil] the endpoint's short SHA, when Woods recorded one
    def sha(side)
      value = @data.dig('range', side, 'git_sha').to_s
      value.match?(/\A[0-9a-f]{7,40}\z/i) ? value[0, 7] : nil
    end

    %w[changed affected flows tables templates risks tests unknowns].each do |key|
      define_method(key) { Array(@data[key]) }
    end

    # @return [Hash] coverage facts, without the complete flag
    def coverage
      (@data['coverage'] || {}).except('complete')
    end

    # @return [Boolean] whether Woods declares the report complete
    def complete?
      @data.dig('coverage', 'complete') == true
    end

    # @return [Integer, nil] the propagation depth Woods applied
    def depth
      @data.dig('parameters', 'depth')
    end

    # @param lens [String]
    # @return [Integer, nil] the tab's one count (C5)
    def count(lens)
      case lens
      when 'changed' then changed.size
      when 'risks' then risks.size
      when 'flows' then flows.size
      when 'tests' then tests.size
      when 'graph' then RangePopulation.typed_identities(changed + affected).uniq.size
      when 'unknown' then unknowns.size
      end
    end

    # @param record [Hash] a changed record
    # @return [Integer, nil] the generation the record belongs to
    def generation_of_change(record)
      record['status'] == 'removed' ? from_generation : to_generation
    end

    # @param record [Hash] any record carrying identifier, type and optionally generation
    # @return [Boolean] whether the record names a unit of the pinned generation
    def current?(record, generation: record['generation'])
      generation == @repository.generation_number &&
        !@repository.graph_node(record['identifier'].to_s, type: record['type'].to_s).nil?
    end

    # @param record [Hash]
    # @return [Boolean] whether the focus URL selects this record: by identifier, and by type when it names one
    def focused?(record)
      @focus.include?(record['identifier'].to_s) && (@focus_type.nil? || record['type'].to_s == @focus_type)
    end

    # A changed record whose source Woods compared on both sides: modified, with a source diff. Overview's
    # View diff and the Changed tab's diff both ask this, so one never promises what the other cannot show.
    #
    # @param record [Hash, nil] a changed record
    # @return [Boolean]
    def diffable?(record)
      record.is_a?(Hash) && record['status'].to_s == 'modified' && record['source_changes'].is_a?(Hash)
    end

    delegate :dependency_only?, :code_change?, to: WoodsMap::RangePopulation

    # Typed-identity reconciliation across changed, affected and tests.
    # @return [Hash{Symbol => Object}]
    def population = @population ||= RangePopulation.build(self)

    # @param identifier [String]
    # @param type [String]
    # @return [Hash, nil] the changed record of this typed unit
    def change_of(identifier, type)
      changed.find { |record| record['identifier'].to_s == identifier.to_s && record['type'].to_s == type.to_s }
    end

    # @param root [Hash] a changed record
    # @return [Array<Hash>] affected records whose witness paths start at it
    def reached_from(root)
      reached_index.fetch(root.values_at('identifier', 'type'), [])
    end

    # @return [Boolean] both endpoints are one generation: nothing can have changed
    def same_payload?
      !from_generation.nil? && from_generation == to_generation
    end

    # One method of a changed unit whose published extent overlaps a hunk in
    # the report's `source_changes`.
    ChangedMethod = Struct.new(:name, :kind, :line, :candidate, keyword_init: true) do
      # @return [String] "self.call" or "full_name"
      def label
        kind == 'singleton' ? "self.#{name}" : name
      end
    end

    # @param change [Hash] a changed record from the report
    # @return [Array<ChangedMethod>] methods of the pinned unit whose extent holds a changed line
    def changed_methods(change)
      return [] unless current?(change, generation: generation_of_change(change))

      marks = line_marks_for(change)
      return [] unless marks

      unit = @repository.unit(change['identifier'], type: change['type'])
      return [] unless unit

      moved_methods(unit, marks)
    rescue IOError
      []
    end

    # @return [Integer, nil] the 0-based position of the first focused changed
    #   record, so a focus URL opens the page that shows it
    def first_focused_change
      changed.index { |record| focused?(record) }
    end

    # @return [Hash, nil] the unit the Graph tab centres on: the first focused
    #   or changed unit the pinned generation has
    def graph_centre
      candidates = changed.select { |c| focused?(c) } + changed
      record = candidates.find { |c| current?(c, generation: generation_of_change(c)) }
      record && { 'identifier' => record['identifier'], 'type' => record['type'] }
    end

    # Changed units at distance 0 and the affected units at theirs, for the
    # graph canvas's emphasis (E-3, E-8); only units of the pinned generation.
    #
    # @return [Array<Emphasis>]
    def emphasis
      changes = changed.select { |c| current?(c, generation: generation_of_change(c)) }
                       .map { |c| Emphasis.new(identifier: c['identifier'], type: c['type'], distance: 0) }
      reached = affected.select { |a| current?(a) }
                        .map { |a| Emphasis.new(identifier: a['identifier'], type: a['type'], distance: a['distance']) }
      (changes + reached).uniq { |e| [e.identifier, e.type] }
    end

    # Root identity => the affected records whose witness paths start there,
    # built once instead of a scan of every affected record per change.
    def reached_index
      @reached_index ||= affected.each_with_object({}) do |record, index|
        roots = Array(record['paths']).filter_map { |path| path['root']&.values_at('identifier', 'type') }
        roots.uniq.each { |root| (index[root] ||= []) << record }
      end
    end
    private :reached_index

    # The emphasis in the shape the graph explorer reads (`blast.affected`).
    GraphBlast = Struct.new(:affected)

    # @return [GraphBlast]
    def graph_blast
      GraphBlast.new(emphasis)
    end

    def line_marks_for(change)
      sc = change['source_changes']
      return nil unless sc.is_a?(Hash) && sc['hunks'].is_a?(Array)

      marks = Since::LineMarks.new(changed: Set.new, removed_after: {}, added: sc['added_lines'],
                                   removed: sc['removed_lines'], coverage: sc['coverage'])
      sc['hunks'].each { |hunk| mark_hunk(marks, hunk) }
      marks
    end
    private :line_marks_for

    def mark_hunk(marks, hunk)
      start, length = Array(hunk['after'])
      return unless start.is_a?(Integer) && length.is_a?(Integer)

      if length.positive?
        start.upto(start + length - 1) { |number| marks.changed << number }
      elsif start.positive?
        marks.removed_after[start] = Array(hunk['before'])[1].to_i
      end
    end
    private :mark_hunk

    def moved_methods(unit, marks)
      entries = Array(unit.dig('metadata', 'methods')).select { |entry| own_method_entry?(entry, unit['identifier']) }
      entries.select { |entry| Since.moved?(marks, entry['line'], entry['end_line']) }.map do |entry|
        ChangedMethod.new(name: entry['name'], kind: entry['kind'],
                          line: References.file_line(unit, entry['line']), candidate: entry['candidate'])
      end
    end
    private :moved_methods

    def own_method_entry?(entry, identifier)
      entry.is_a?(Hash) && entry['owner'] == identifier &&
        entry['name'].is_a?(String) && entry['line'].is_a?(Integer) && entry['end_line'].is_a?(Integer)
    end
    private :own_method_entry?
  end
end
