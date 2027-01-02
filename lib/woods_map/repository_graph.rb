# frozen_string_literal: true

module WoodsMap
  # Semantic graph and graph-analysis queries on {Repository} so controllers,
  # views and collaborators do not reach into raw +graph+ or +graph_analysis+
  # hash internals.
  module RepositoryGraph
    # Published hub records resolved to their primary unit type.
    #
    # @param limit [Integer, nil] optional cap on raw hub records inspected
    # @return [Array<Hash{Symbol => Object}>] +{ identifier:, type:, dependents: }+
    def hubs(limit: nil)
      raw = Array(graph_analysis['hubs'])
      raw = raw.first(limit) if limit
      raw.filter_map do |hub|
        identifier = hub['identifier']
        type = graph_node(identifier)&.dig('type')
        type && { identifier: identifier, type: type, dependents: hub['dependent_count'] }
      end
    end

    # @return [Boolean] whether the generation publishes +domain_clusters+
    def domain_clusters_published?
      graph_analysis.key?('domain_clusters')
    end

    # @return [Array<Hash>] published domain clusters, empty when absent
    def domain_clusters
      Array(graph_analysis['domain_clusters'])
    end

    # @return [Hash, nil] pagerank map from +graph_analysis.json+
    def analysis_pagerank
      graph_analysis['pagerank']
    end

    # @return [Hash, nil] pagerank map from +dependency_graph.json+
    def graph_pagerank
      graph['pagerank']
    end

    # @return [Array<String>] unmodelled table names published by graph analysis
    def unmodelled_tables
      Array(graph_analysis['unmodelled_tables']).map do |table|
        table.is_a?(Hash) ? (table['table'] || table['name']).to_s : table.to_s
      end
    end

    # Outgoing edges of a unit, resolving primary vs coexisting variant nodes.
    #
    # @param identifier [String]
    # @param type [String, nil]
    # @return [Array<Hash>]
    def edges_from(identifier, type: nil)
      id = identifier.to_s
      raw = if type.nil? || graph_node(id)&.dig('type').to_s == type.to_s
              graph.dig('edges', id)
            else
              graph_node(id, type: type)&.dig('edges')
            end
      Array(raw)
    end

    # Reverse typed edges pointing at +identifier+.
    #
    # @param identifier [String]
    # @return [Array<Hash>]
    def reverse_edges_to(identifier)
      Array(graph.dig('reverse_via', identifier.to_s))
    end

    # @return [Hash{String => String}] model identifier => the table its graph node names
    def model_tables
      snapshot.fetch(:model_tables) do
        Hash(graph['nodes']).each_with_object({}) do |(identifier, node), tables|
          tables[identifier] = node['table'] if node['type'] == 'model' && node['table']
        end
      end
    end

    # Published identifiers indexed under one unit type.
    #
    # @param type [String]
    # @return [Array<String>]
    def type_index(type)
      ids = graph.dig('type_index', type.to_s)
      ids.is_a?(Array) ? ids : []
    end
  end
end
