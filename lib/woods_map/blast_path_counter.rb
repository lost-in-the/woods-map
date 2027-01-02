# frozen_string_literal: true

require 'set'

module WoodsMap
  # Count distinct typed unit sequences before display filtering. Compare
  # definite edges with all plausible interpretations of untyped edges.
  # Agreement proves the total even when some duplicate records lack types.
  class BlastPathCounter
    def initialize(graph, focus:, depth:)
      @reverse = graph.fetch('reverse_via', {})
      @types = recorded_types(graph)
      @focus = focus.to_set { |id| [id, graph.dig('nodes', id, 'type').to_s] }
      @depth = depth.to_i.clamp(1, BlastRadius::MAX_DEPTH)
    end

    # @return [Hash] typed unit => count, or nil when the evidence is ambiguous
    def counts
      definite = totals(false)
      possible = totals(true)
      possible.each_key { |key| possible[key] = nil unless definite[key] == possible[key] }
      possible
    end

    private

    def recorded_types(graph)
      types = Hash.new { |hash, id| hash[id] = Set.new }
      graph.fetch('nodes', {}).each { |id, node| types[id] << node['type'].to_s }
      Array(graph['variants']).each { |node| types[node['identifier']] << node['type'].to_s }
      record_index(types, graph.fetch('type_index', {}))
      record_edge_types(types)
      types
    end

    def record_index(types, index)
      index.each { |type, ids| ids.each { |id| types[id] << type } }
    end

    def record_edge_types(types)
      @reverse.each do |id, edges|
        edges.each do |edge|
          types[id] << edge['type'] if edge['type'].present?
          types[edge['source']] << edge['source_type'] if edge['source_type'].present?
        end
      end
    end

    def candidates(id, explicit, possible)
      return [explicit] if explicit.present?

      types = @types[id]
      return types if types.one? && types.exclude?('')
      return [] unless possible

      types.empty? ? [''] : types
    end

    def neighbors(key, possible)
      id, type = key
      result = Set.new
      Array(@reverse[id]).each do |edge|
        next unless candidates(id, edge['type'], possible).include?(type)

        source = edge['source'].to_s
        candidates(source, edge['source_type'], possible).each do |source_type|
          target = [source, source_type]
          result << target unless target == key || @focus.include?(target)
        end
      end
      result
    end

    # No self edges or focus reentry. Up to three hops, the only remaining
    # repeat is F -> A -> B -> A. Subtract just those walks, once per focus
    # that reaches A directly. No path list or per-unit cap is needed.
    def totals(possible)
      edges = Hash.new { |hash, key| hash[key] = neighbors(key, possible) }
      direct = @focus.flat_map { |key| edges[key].to_a }.tally
      return direct if @depth == 1

      second = Hash.new(0)
      direct.each { |key, n| edges[key].each { |dest| second[dest] += n } }
      result = direct.merge(second) { |_, a, b| a + b }
      return result if @depth == 2

      add_third_level(result, edges, direct, second)
    end

    def add_third_level(result, edges, direct, second)
      second.each do |key, n|
        edges[key].each do |dest|
          back = direct.key?(dest) && edges[dest].include?(key) ? direct[dest] : 0
          result[dest] = result.fetch(dest, 0) + n - back
        end
      end
      result
    end
  end
end
