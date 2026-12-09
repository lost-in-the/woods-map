# frozen_string_literal: true

require 'digest'
require 'set'

module WoodsMap
  # The blast radius of a focus set (E-9, pre-change mode): the units the
  # graph's reverse edges reach within a depth, each with the path that
  # explains it, its PageRank weight and the analysis notes. The same
  # propagation the impact report describes (E-3), over one generation and
  # no range.
  class BlastRadius
    # One affected unit: how far, by which mechanism, from which unit, along which shortest path,
    # and how many distinct bounded paths reach it within the traversal depth.
    Affected = Struct.new(:identifier, :type, :distance, :via, :from, :path, :path_count, keyword_init: true)

    MAX_DEPTH = 3
    # Upper bound on per-unit path counting within MAX_DEPTH (avoids blow-up on dense hubs).
    MAX_PATHS = 99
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
    def type_of(identifier)
      @graph.dig('nodes', identifier, 'type').to_s
    end

    # @param identifier [String]
    # @return [Float] the PageRank weight
    def weight(identifier)
      @graph.dig('pagerank', identifier).to_f
    end

    # Distinct typed units with an edge to this one in the generation's
    # graph (`reverse_via` records carry the source's type). It is not the
    # count graph_analysis gives a hub, which Woods takes per identifier when
    # it analyses the graph; {#notes} labels that one as such.
    #
    # @param identifier [String]
    # @return [Integer] typed units that depend on it
    def dependent_count(identifier)
      Array(@graph.dig('reverse_via', identifier))
        .reject { |record| (record['source_type'] || type_of(record['source'].to_s)) == 'doc' }
        .map { |record| [record['source'], record['source_type'] || type_of(record['source'].to_s)] }.uniq.size
    end

    # @return [Array<Affected>] every unit within reach, breadth first, before the filters
    def reached
      @reached ||= collect
    end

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
    def documentation
      affected.select { |unit| unit.type == 'doc' }
    end

    # @return [Array<Affected>] headline count, including documentation only by explicit choice
    def counted
      show == 'with_docs' ? affected : affected.reject { |unit| unit.type == 'doc' }
    end

    # @return [Array<Affected>] one edge away from the focus
    def direct
      counted.select { |a| a.distance == 1 }
    end

    # @return [Array<Affected>] further away
    def transitive
      counted.select { |a| a.distance > 1 }
    end

    # @return [Array<String>] the focus and the affected identifiers
    def involved
      focus + affected.map(&:identifier)
    end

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
      reached.map(&:via).tally.sort.to_h
    end

    # @return [String] a flowchart of the paths, focus to affected, with the mechanism on each edge
    def mermaid
      ids = mermaid_node_ids
      lines = ['flowchart LR']
      involved.uniq.each { |id| lines << "  #{ids[id]}[\"#{id}\"]" }
      affected.each { |a| lines << "  #{ids[a.from]} -- #{a.via} --> #{ids[a.identifier]}" }
      lines << '  classDef focus stroke-width:3px' if focus.any?
      focus.each { |id| lines << "  class #{ids[id]} focus" }
      lines.join("\n")
    end

    private

    def list(value)
      Array(value).flat_map { |v| v.to_s.split(',') }.map(&:strip).reject(&:empty?).uniq
    end

    # Breadth first over the reverse edges, keeping the shortest path per typed
    # unit and counting distinct simple routes level-synchronously up to {@depth},
    # never re-entering focus or mutating the active frontier's counts in place.
    def collect
      state = { focus_set: focus.to_set, total: Hash.new(0), by_key: {} }
      level_paths = focus.to_h { |id| [[id, type_of(id)], 1] }
      frontier = focus.map { |id| [id, type_of(id), 0, []] }
      @depth.times { frontier, level_paths = step_level(frontier, level_paths, state) }
      state[:by_key].each { |key, affected| affected.path_count = [state[:total].fetch(key, 1), MAX_PATHS].min }
      state[:by_key].values
    end

    def step_level(frontier, level_paths, state)
      next_frontier = []
      next_paths = Hash.new(0)
      frontier.each { |node| step_edges(node, level_paths.fetch(node[0, 2], 1), state, next_paths, next_frontier) }
      next_paths.each { |key, count| state[:total][key] = [state[:total][key] + count, MAX_PATHS].min }
      [next_frontier, next_paths]
    end

    def step_edges(node, add, state, next_paths, next_frontier)
      seen = Set.new
      Array(@graph.dig('reverse_via', node[0])).each do |edge|
        key = [edge['source'].to_s, (edge['source_type'] || type_of(edge['source'].to_s)).to_s]
        next if skip_edge?(node, key, state[:focus_set]) || !seen.add?(key)

        next_paths[key] = [next_paths[key] + add, MAX_PATHS].min
        record_affected(node, key, edge, state, next_frontier) unless state[:by_key].key?(key)
      end
    end

    def record_affected(node, key, edge, state, next_frontier)
      record = build_affected(node, key, edge)
      state[:by_key][key] = record
      next_frontier << [key[0], key[1], record.distance, record.path]
    end

    def skip_edge?(node, key, focus_set)
      key == node[0, 2] || focus_set.include?(key[0]) ||
        node[3].any? { |from, _via, to| from == key[0] || to == key[0] }
    end

    def build_affected(node, key, edge)
      Affected.new(identifier: key[0], type: key[1], via: edge['via'].to_s, from: node[0],
                   distance: node[2] + 1, path: node[3] + [[node[0], edge['via'].to_s, key[0]]], path_count: 1)
    end

    def keep?(affected)
      return false if @types&.exclude?(affected.type)
      return false if @via&.exclude?(affected.via)

      HIDDEN.fetch(@show, []).exclude?(affected.type)
    end

    def mermaid_node_ids
      unique = involved.uniq
      grouped = unique.group_by { |id| sanitize_node_id(id) }
      unique.index_with do |id|
        base = sanitize_node_id(id)
        grouped[base].size > 1 ? "#{base}_#{Digest::SHA256.hexdigest(id)[0, 6]}" : base
      end
    end

    def sanitize_node_id(identifier) = identifier.gsub(/[^A-Za-z0-9_]/, '_').presence || 'n'
  end
end
