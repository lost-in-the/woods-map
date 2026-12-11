# frozen_string_literal: true

require 'digest'

module WoodsMap
  # Cytoscape data shaped from published typed nodes and edges. Absent attributes
  # stay nil, and identifier-level analysis is not presented as typed analysis.
  class GraphElements
    # @param repository [Repository] the request's pinned generation
    # @param focus [Array(String, String)] identifier and type
    def initialize(repository, focus)
      @repository = repository
      @graph = repository.graph
      @analysis = repository.graph_analysis
      @focus = focus
      @hubs = Array(@analysis['hubs']).to_h { |hub| [hub['identifier'], true] }
      @cycles = Array(@analysis['cycles']).flatten.index_with(true)
      @bridges = Array(@analysis['bridges']).each_with_object({}) do |bridge, map|
        map[bridge['identifier']] = bridge['score'] if bridge.is_a?(Hash) && bridge['identifier']
      end
    end

    # Stable, unambiguous typed identity; the full digest avoids truncating collisions.
    # @param identity [Array(String, String)] identifier and type
    # @return [String]
    def self.node_id(identity)
      "n_#{Digest::SHA256.hexdigest(identity.to_json)}"
    end

    # The edge's element id: typed endpoints plus mechanism, as the JSON carries it.
    # The Graph tab's list rows carry it too, so a row and its drawn edge pair up.
    # @param edge [Neighbourhood::Edge]
    # @return [String]
    def self.edge_id(edge)
      "e_#{Digest::SHA256.hexdigest([[edge.from, edge.from_type], edge.via, [edge.to, edge.to_type]].to_json)}"
    end

    # @!method node_id(identity)
    #   @param identity [Array(String, String)] identifier and type
    #   @return [String] see {.node_id}
    delegate :node_id, to: :class

    # @param identity [Array(String, String)] identifier and type
    # @return [String, nil] an explicitly published package
    def package(identity)
      record(identity)&.dig('package')
    end

    # @param identity [Array(String, String)] identifier and type
    # @return [Hash] Cytoscape node, without interpreting a missing attribute
    def node(identity)
      identifier, type = identity
      raw = record(identity) || {}
      { 'data' => {
        'id' => node_id(identity), 'identifier' => identifier, 'type' => type,
        'label' => PlainWords.unit_name(identifier, type), 'type_label' => CopyHelper.type_label(type),
        'focus' => identity == @focus, 'file_path' => raw['file_path'], 'package' => raw['package']
      }.merge(node_metrics(identifier, raw)) }
    end

    # @param edge [Neighbourhood::Edge]
    # @return [Hash] Cytoscape edge, retaining published relationship attributes
    def edge(edge)
      from = [edge.from, edge.from_type]
      to = [edge.to, edge.to_type]
      raw = raw_edge(edge)
      { 'data' => { 'id' => self.class.edge_id(edge), 'source' => node_id(from), 'target' => node_id(to),
                    'via' => edge.via, 'via_label' => PlainWords.via(edge.via), 'depth' => edge.depth,
                    'through' => raw['through'], 'cross_database' => raw['cross_database'] } }
    end

    private

    def node_metrics(identifier, raw)
      {
        'pagerank' => @graph.dig('pagerank', identifier),
        'change_frequency' => raw['change_frequency'],
        'commit_count' => (raw['commit_count'] if raw['commit_count'].is_a?(Integer)),
        'loc' => (raw['loc'] if raw['loc'].is_a?(Integer)),
        'hub' => (@hubs.key?(identifier) if @analysis.key?('hubs')),
        'cycle' => (@cycles.key?(identifier) if @analysis.key?('cycles')),
        'bridge_score' => (@bridges[identifier] if @analysis.key?('bridges'))
      }
    end

    def record(identity)
      @repository.graph_node(identity.first, type: identity.last)
    end

    def raw_edge(edge)
      Array(outgoing(edge)).find do |candidate|
        type = candidate['type'] || @repository.graph_node(candidate['target'])&.dig('type')
        candidate['target'] == edge.to && type == edge.to_type && candidate['via'].to_s == edge.via
      end || {}
    end

    def outgoing(edge)
      primary = @repository.graph_node(edge.from)&.dig('type') == edge.from_type
      primary ? @graph.dig('edges', edge.from) : record([edge.from, edge.from_type])&.dig('edges')
    end
  end
end
