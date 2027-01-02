# frozen_string_literal: true

require 'set'
require_relative 'blast_path_choices'

module WoodsMap
  # Count distinct typed unit sequences before display filtering.
  class BlastPathCounter
    include BlastPathChoices

    def initialize(graph, focus:, depth:)
      @reverse = graph.fetch('reverse_via', {})
      @types = recorded_types(graph)
      @focus = focus.to_set { |id| [id, graph.dig('nodes', id, 'type').to_s] }
      @depth = depth.to_i.clamp(1, BlastRadius::MAX_DEPTH)
    end

    # @return [Hash] typed unit => count, or nil when the evidence is ambiguous
    def counts
      totals.transform_values { |value| value if value.is_a?(Integer) }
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

    def candidates(id, explicit)
      return [explicit] if explicit.present?

      types = @types[id].to_a
      types.empty? ? [''] : types
    end

    # A record selects exactly one pair of endpoint types. Parallel
    # mechanisms reaching the same typed neighbor count once (logical OR).
    def neighbors(key)
      id, type = key
      result = Hash.new(0)
      Array(@reverse[id]).each_with_index do |edge, index|
        source = edge['source'].to_s
        targets = candidates(id, edge['type'])
        next unless targets.include?(type)

        sources = candidates(source, edge['source_type'])
        sources.each do |other|
          dest = [source, other]
          next if dest == key || @focus.include?(dest)

          weight = edge_weight([id, index], targets, sources, type, other)
          result[dest] = combine(result[dest], weight, :|)
        end
      end
      result
    end

    # Up to three hops, the only repeat after excluding focus reentry
    # and self edges is F -> A -> B -> A. Remove its prefix before
    # extending B -> A, under the same type assignments.
    def totals
      edges = Hash.new { |hash, key| hash[key] = neighbors(key) }
      direct = advance(@focus.index_with(1), edges)
      result = direct.dup
      level = direct
      (2..@depth).each do |hop|
        level = advance(level, edges, hop == 3 ? direct : {})
        level.each { |key, n| result[key] = combine(result[key], n, :+) }
      end
      result
    end

    def advance(previous, edges, direct = {})
      counts = Hash.new(0)
      # Fold all variants of an identifier together before adding unrelated
      # records. Equal alternatives then collapse to one integer immediately.
      previous.keys.group_by(&:first).each_value do |keys|
        subtotal = contributions(keys, previous, edges, direct)
        subtotal.each { |dest, n| counts[dest] = combine(counts[dest], n, :+) }
      end
      counts
    end

    def contributions(keys, previous, edges, direct)
      counts = Hash.new(0)
      keys.each do |key|
        n = previous.fetch(key)
        edges[key].each do |dest, weight|
          back = direct.key?(dest) ? combine(direct[dest], edges[dest][key], :*) : 0
          paths = combine(combine(n, back, :-), weight, :*)
          counts[dest] = combine(counts[dest], paths, :+)
        end
      end
      counts
    end
  end
end
