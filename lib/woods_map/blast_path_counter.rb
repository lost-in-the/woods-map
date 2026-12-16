# frozen_string_literal: true

require 'set'

module WoodsMap
  # Exact bounded count of distinct simple typed node-sequence routes from a
  # focus set through {BlastRadius::MAX_DEPTH} (<= 3), capped per endpoint at
  # {BlastRadius::MAX_PATHS}.
  #
  # With focus reentry and self-loops excluded, every length-1 and length-2
  # typed walk is simple, and a length-3 typed walk (f -> u -> v -> w) fails
  # simplicity if and only if u == w. Subtracting P1(w) when v is a neighbour
  # of w produces exact simple typed route counts in linear time over the
  # explored adjacency lists, independent of neighbour order.
  class BlastPathCounter
    # @param graph [Hash] published graph payload with 'nodes' and 'reverse_via'
    # @param focus [Array<String>] valid focus identifiers
    # @param depth [Integer] traversal depth (1..BlastRadius::MAX_DEPTH)
    # @param cap [Integer] per-unit path count cap
    def initialize(graph, focus:, depth:, cap: BlastRadius::MAX_PATHS)
      @graph = graph
      @focus = focus
      @focus_set = focus.to_set
      @depth = depth.to_i.clamp(1, BlastRadius::MAX_DEPTH)
      @cap = cap
      @neighbors_cache = {}
    end

    # @return [Hash{Array(String, String) => Integer}] typed key => capped simple route count
    def counts
      p1 = count_depth_one
      p2 = @depth >= 2 ? count_depth_two(p1) : {}
      p3 = @depth >= 3 ? count_depth_three(p1, p2) : {}
      combine(p1, p2, p3)
    end

    private

    def count_depth_one
      counts = Hash.new(0)
      @focus.each do |id|
        neighbors([id, type_of(id)]).each { |key| counts[key] += 1 }
      end
      counts
    end

    def count_depth_two(depth_one)
      counts = Hash.new(0)
      depth_one.each do |node_key, node_count|
        neighbors(node_key).each { |next_key| counts[next_key] += node_count }
      end
      counts
    end

    def count_depth_three(depth_one, depth_two)
      counts = Hash.new(0)
      depth_two.each do |mid_key, mid_count|
        neighbors(mid_key).each do |end_key|
          back = depth_one[end_key]
          simple = back.positive? && neighbors(end_key).include?(mid_key) ? mid_count - back : mid_count
          counts[end_key] += simple if simple.positive?
        end
      end
      counts
    end

    def combine(*levels)
      totals = Hash.new(0)
      levels.each do |level|
        level.each { |key, count| totals[key] += count }
      end
      totals.transform_values { |total| [total, @cap].min }
    end

    def neighbors(node_key)
      @neighbors_cache[node_key] ||= begin
        set = Set.new
        Array(@graph.dig('reverse_via', node_key[0])).each do |edge|
          source = edge['source'].to_s
          next if @focus_set.include?(source)

          key = [source, (edge['source_type'] || type_of(source)).to_s]
          set.add(key) unless key == node_key
        end
        set
      end
    end

    def type_of(identifier) = @graph.dig('nodes', identifier, 'type').to_s
  end
end
