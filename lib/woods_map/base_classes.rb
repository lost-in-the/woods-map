# frozen_string_literal: true

module WoodsMap
  # Application-owned inheritance base classes extracted from published
  # `via: 'inheritance'` edges in `dependency_graph.json`. Used by Landscape
  # Structure to surface base classes (`ApplicationController`, `ApplicationJob`,
  # `ApplicationRecord`, custom bases) with two or more direct subclasses.
  class BaseClasses
    MIN_SUBCLASSES = 2

    Entry = Struct.new(:identifier, :type, :file_path, :subclasses, keyword_init: true)

    # @param graph [Hash] published dependency graph
    def initialize(graph)
      @graph = graph || {}
      @nodes = Hash(@graph['nodes'])
    end

    # @return [Array<Entry>] app-owned base classes with at least {MIN_SUBCLASSES} subclasses
    def all
      @all ||= build_entries
    end

    private

    def build_entries
      entries = collect_subclasses.filter_map do |identifier, subclasses|
        node = @nodes[identifier]
        next unless app_owned_node?(node)

        unique_subs = subclasses.uniq.sort_by(&:first)
        next if unique_subs.size < MIN_SUBCLASSES

        Entry.new(identifier: identifier, type: node['type'].to_s,
                  file_path: node['file_path'].to_s, subclasses: unique_subs)
      end
      entries.sort_by { |entry| [-entry.subclasses.size, entry.identifier] }
    end

    def collect_subclasses
      by_base = Hash.new { |h, k| h[k] = [] }
      collect_from_reverse_via(by_base)
      collect_from_edges(by_base) if by_base.empty?
      by_base
    end

    def collect_from_reverse_via(by_base)
      Hash(@graph['reverse_via']).each do |base_id, dependents|
        Array(dependents).each do |dep|
          next unless dep.is_a?(Hash) && dep['via'].to_s == 'inheritance'

          source = dep['source'].to_s
          source_type = (dep['source_type'] || @nodes.dig(source, 'type')).to_s
          by_base[base_id] << [source, source_type] unless source.empty? || source_type.empty?
        end
      end
    end

    def collect_from_edges(by_base)
      Hash(@graph['edges']).each do |source, edges|
        source_type = @nodes.dig(source, 'type').to_s
        next if source_type.empty?

        Array(edges).each do |edge|
          next unless edge.is_a?(Hash) && edge['via'].to_s == 'inheritance'

          target = edge['target'].to_s
          by_base[target] << [source, source_type] unless target.empty?
        end
      end
    end

    def app_owned_node?(node)
      return false unless node.is_a?(Hash)

      path = node['file_path'].to_s
      !path.empty? && !path.start_with?('/') && Components::EXCLUDED.exclude?(node['type'].to_s)
    end
  end
end
