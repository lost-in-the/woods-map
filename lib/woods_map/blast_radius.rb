# frozen_string_literal: true

require 'set'

module WoodsMap
  # The blast radius of a focus set (E-9, pre-change mode): the units the
  # graph's reverse edges reach within a depth, each with the path that
  # explains it, its PageRank weight and the analysis notes. The same
  # propagation the impact report describes (E-3), over one generation and
  # no range.
  class BlastRadius
    # One affected unit: how far, by which mechanism(s), from which unit, along which path.
    Affected = Struct.new(:identifier, :type, :distance, :via, :from, :from_type, :path, :typed_path, :vias,
                          keyword_init: true) do
      # @return [Array<String>] every distinct mechanism on the direct edge reaching this unit
      def vias
        Array(self[:vias]).presence || [via.to_s.presence || 'unknown']
      end

      # @return [Array<Array(String, String, String, String, String)>] typed path steps
      def typed_path
        Array(self[:typed_path]).presence || Array(path).map { |f, v, t| [f, nil, v, t, nil] }
      end

      # @return [Array<String>] every distinct mechanism along the path (including unknown)
      def path_mechanisms
        steps = Array(path).flat_map { |_, step_via, _| step_via.to_s.split(', ').map(&:strip) }
        (steps + vias).map { |m| m.presence || 'unknown' }.uniq
      end
    end

    MAX_DEPTH = 3
    # Affected rows one page of the impact list shows; the pager reaches the rest.
    LIST_PER_PAGE = 300
    # The "show" control: which unit types a view hides.
    HIDDEN = { 'no_tests' => %w[test_mapping test_support],
               'no_views' => %w[view_template view_component component] }.freeze

    # @param repository [WoodsMap::Repository]
    # @param focus [Array<String>, String, nil] identifiers, comma-separated or repeated
    # @param depth [Integer, String] 1 to 3
    # @param filters [Hash] :types and :via (lists to keep among the affected), :show (all, no_tests, no_views)
    def initialize(repository, focus:, depth: 2, filters: {})
      @graph = repository.graph
      @analysis = repository.graph_analysis
      @focus, @unknown = list(focus).partition { |id| @graph.fetch('nodes', {}).key?(id) }
      @depth = depth.to_i.clamp(1, MAX_DEPTH)
      @types = list(filters[:types]).presence
      @via = list(filters[:via]).presence
      @show = (HIDDEN.keys + ['with_docs']).include?(filters[:show].to_s) ? filters[:show].to_s : 'all'
    end

    attr_reader :focus, :unknown, :depth, :show

    # @!method empty?
    #   @return [Boolean] no focus unit exists in the generation
    delegate :empty?, to: :focus

    # @param identifier [String]
    # @return [String] the unit type the graph records
    def type_of(identifier) = @graph.dig('nodes', identifier, 'type').to_s

    # @param identifier [String]
    # @return [Float] the PageRank weight
    def weight(identifier) = @graph.dig('pagerank', identifier).to_f

    # Distinct typed units with an edge to this one in the generation's
    # graph (`reverse_via` records carry the source's type). It is not the
    # count graph_analysis gives a hub, which Woods takes per identifier when
    # it analyses the graph; {#notes} labels that one as such.
    #
    # @param identifier [String]
    # @return [Integer] typed units that depend on it
    def dependent_count(identifier)
      target_type = type_of(identifier)
      reverse_edges_for(identifier, target_type)
        .reject { |record| (record['source_type'] || type_of(record['source'].to_s)) == 'doc' }
        .map { |record| [record['source'], record['source_type'] || type_of(record['source'].to_s)] }.uniq.size
    end

    # @return [Integer, nil] distinct paths within depth, or nil for ambiguous evidence
    def path_count(unit)
      @path_counts ||= BlastPathCounter.new(@graph, focus: focus, depth: depth).counts
      @path_counts[[unit.identifier, unit.type]]
    end

    # @return [Array<Affected>] every unit within reach, breadth first, before the filters
    def reached = @reached ||= collect

    # Nearest first; within a distance by PageRank weight, heaviest first, so
    # units nothing depends on (documentation that mentions the focus) sink
    # below the ones a change would ripple through; then by type and name.
    #
    # @return [Array<Affected>] after the type, mechanism and show filters
    def affected
      @affected ||= reached.select { |a| keep?(a) }
                           .sort_by { |a| [a.distance, -weight(a.identifier), a.type, a.identifier] }
    end

    # @return [Array<Affected>] documentation remains listed apart from recorded dependents
    def documentation = affected.select { |unit| unit.type == 'doc' }

    # @return [Array<Affected>] headline count, including documentation only by explicit choice
    def counted = show == 'with_docs' ? affected : affected.reject { |unit| unit.type == 'doc' }

    # @return [Array<Affected>] one edge away from the focus
    def direct = counted.select { |a| a.distance == 1 }

    # @return [Array<Affected>] further away
    def transitive = counted.select { |a| a.distance > 1 }

    # @return [Array<String>] the focus and the affected identifiers
    def involved = focus + affected.map(&:identifier)

    # @param identifier [String]
    # @return [Array<String>] notes from the analysis: hub, cycle, bridge.
    #   A hub's count is graph_analysis', per identifier, and says so.
    def notes(identifier)
      notes = []
      notes << "key unit, #{hubs[identifier]} dependents by identifier" if hubs.key?(identifier)
      notes << 'in a cycle' if cycles.include?(identifier)
      notes << 'bridge' if bridges.include?(identifier)
      notes
    end

    # @return [Hash{String => Integer}] hub identifier => dependent count
    def hubs
      @hubs ||= Array(@analysis['hubs']).to_h { |h| [h['identifier'].to_s, h['dependent_count'].to_i] }
    end

    # @return [Set<String>] every unit on a reported cycle
    def cycles
      @cycles ||= Array(@analysis['cycles']).flatten.to_set(&:to_s)
    end

    # @return [Set<String>] every unit at either end of a bridge
    def bridges
      @bridges ||= Array(@analysis['bridges']).flat_map { |b| b.is_a?(Hash) ? [b['source'], b['target']] : Array(b) }
                                              .to_set(&:to_s)
    end

    # @return [Hash{String => Integer}] unit type => reached units, for the filters
    def type_counts
      reached.map(&:type).tally.sort.to_h
    end

    # @return [Hash{String => Integer}] mechanism => reached units
    def via_counts
      reached.flat_map(&:vias).tally.sort.to_h
    end

    # @return [String] a flowchart of the paths, focus to affected, with the mechanism on each edge
    def mermaid
      lines = ['flowchart LR']
      involved.uniq.each { |id| lines << "  #{node_id(id)}[\"#{id}\"]" }
      affected.each { |a| lines << "  #{node_id(a.from)} -- #{a.via} --> #{node_id(a.identifier)}" }
      lines << '  classDef focus stroke-width:3px' if focus.any?
      focus.each { |id| lines << "  class #{node_id(id)} focus" }
      lines.join("\n")
    end

    private

    def list(value)
      Array(value).flat_map { |v| v.to_s.split(',') }.map(&:strip).reject(&:empty?).uniq
    end

    # Breadth first over the typed reverse edges, one path per typed unit, the focus never re-entered.
    def collect
      seen = focus.to_set { |id| [id, type_of(id)] }
      queue = focus.map { |id| [id, type_of(id), 0, [], []] }
      found = []
      until queue.empty?
        id, node_type, distance, path, typed_path = queue.shift
        next if distance >= @depth

        expand(id, node_type, path, typed_path, seen).each do |affected|
          affected.distance = distance + 1
          found << affected
          queue << [affected.identifier, affected.type, distance + 1, affected.path, affected.typed_path]
        end
      end
      found
    end

    # The dependents of one typed unit not seen before, retaining all edge mechanisms per typed source.
    def expand(identifier, target_type, path, typed_path, seen)
      grouped = reverse_edges_for(identifier, target_type).group_by do |edge|
        source = edge['source'].to_s
        [source, edge['source_type'].to_s.presence || type_of(source)]
      end
      grouped.filter_map do |(source, source_type), edges|
        next unless seen.add?([source, source_type])

        build_affected(identifier, target_type, source, source_type, edges, path, typed_path)
      end
    end

    def build_affected(identifier, target_type, source, source_type, edges, path, typed_path) # rubocop:disable Metrics/ParameterLists
      mechanisms = edges.map { |edge| normalize_via(edge['via']) }.uniq
      step_via = mechanisms.size > 1 ? mechanisms.join(', ') : mechanisms.first
      Affected.new(identifier: source, type: source_type, via: mechanisms.first, vias: mechanisms,
                   from: identifier, from_type: target_type,
                   path: path + [[identifier, step_via, source]],
                   typed_path: typed_path + [[identifier, target_type, step_via, source, source_type]])
    end

    def reverse_edges_for(identifier, target_type)
      primary_type = type_of(identifier)
      Array(@graph.dig('reverse_via', identifier)).select do |edge|
        (edge['type'].to_s.presence || primary_type) == target_type
      end
    end

    def normalize_via(value)
      value.to_s.strip.presence || 'unknown'
    end

    def keep?(affected)
      return false if @types&.exclude?(affected.type)
      return false if @via && (affected.vias & @via).empty?

      HIDDEN.fetch(@show, []).exclude?(affected.type)
    end

    def node_id(identifier)
      identifier.gsub(/[^A-Za-z0-9_]/, '_')
    end
  end
end
