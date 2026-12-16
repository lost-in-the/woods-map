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
      @node_ids = {}
      @outgoing_index = {}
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

    # @param identity [Array(String, String)] identifier and type
    # @return [String] memoized per-instance node id (see {.node_id})
    def node_id(identity)
      @node_ids[identity] ||= self.class.node_id(identity)
    end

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
        'focus' => identity == @focus, 'file_path' => raw['file_path'],
        'pagerank' => @graph.dig('pagerank', identifier), 'change_frequency' => raw['change_frequency'],
        'hub' => (@hubs.key?(identifier) if @analysis.key?('hubs')),
        'cycle' => (@cycles.key?(identifier) if @analysis.key?('cycles')), 'package' => raw['package']
      } }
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

    def record(identity)
      @repository.graph_node(identity.first, type: identity.last)
    end

    def raw_edge(edge)
      index = @outgoing_index[[edge.from, edge.from_type]] ||= index_outgoing(edge)
      index[[edge.to, edge.to_type, edge.via]] || {}
    end

    def index_outgoing(edge)
      Array(outgoing(edge)).each_with_object({}) do |candidate, map|
        type = candidate['type'] || @repository.graph_node(candidate['target'])&.dig('type')
        key = [candidate['target'], type, candidate['via'].to_s]
        map[key] ||= candidate
      end
    end

    def outgoing(edge)
      primary = @repository.graph_node(edge.from)&.dig('type') == edge.from_type
      primary ? @graph.dig('edges', edge.from) : record([edge.from, edge.from_type])&.dig('edges')
    end
  end
end
