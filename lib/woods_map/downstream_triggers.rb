# frozen_string_literal: true

module WoodsMap
  # Summarises downstream side effects reachable in 1 to 3 hops from a service,
  # job, handler, mailer, or controller unit using only published forward edges
  # in `dependency_graph.json`: background jobs, mailers, and feature-flag gates.
  class DownstreamTriggers
    APPLICABLE_TYPES = %w[service job controller poro lib mailer].freeze
    MAX_HOPS = 3
    TRAVERSAL_SKIP_VIAS = %w[test_coverage doc_reference package_dependency inheritance].freeze
    TRAVERSAL_SKIP_TYPES = %w[test_mapping test_support factory doc migration route route_file database_table].freeze

    Trigger = Struct.new(:identifier, :type, :kind, :hop, :via_path, keyword_init: true)

    # @param repository [WoodsMap::Repository]
    # @param unit [Hash]
    # @return [DownstreamTriggers]
    def self.for(repository, unit) = new(repository, unit)

    # @param repository [WoodsMap::Repository]
    # @param unit [Hash]
    def initialize(repository, unit)
      @repository = repository
      @unit = unit
      @graph = repository.graph || {}
      @nodes = Hash(@graph['nodes'])
      @edges = Hash(@graph['edges'])
    end

    def applicable? = APPLICABLE_TYPES.include?(@unit['type'].to_s)

    def any? = applicable? && triggers.any?

    def triggers = @triggers ||= applicable? ? discover : []

    def grouped
      {
        jobs: triggers.select { |t| t.kind == :job },
        mailers: triggers.select { |t| t.kind == :mailer },
        flags: triggers.select { |t| t.kind == :feature_flag }
      }
    end

    private

    def discover
      root = [@unit['identifier'].to_s, @unit['type'].to_s]
      @found = {}
      @visited = { root => 0 }
      @queue = [[root, 0, []]]
      collect_unit_flags
      traverse
      @found.values.sort_by { |t| [t.hop, kind_rank(t.kind), t.identifier] }
    end

    def traverse
      while (current, hop, path = @queue.shift)
        next if hop >= MAX_HOPS

        edges_for(current).each { |edge| process_edge(edge, hop + 1, path) }
      end
    end

    def edges_for(node)
      identifier, type = node
      primary_type = @nodes.dig(identifier, 'type').to_s
      if type.empty? || primary_type == type
        Array(@edges[identifier])
      elsif @repository.respond_to?(:graph_node)
        record = @repository.graph_node(identifier, type: type)
        Array(record&.dig('edges'))
      else
        []
      end
    end

    def process_edge(edge, next_hop, path)
      return unless edge.is_a?(Hash)

      via = edge['via'].to_s
      target = edge['target'].to_s
      return if target.empty? || TRAVERSAL_SKIP_VIAS.include?(via)

      type = (edge['type'] || @nodes.dig(target, 'type')).to_s
      return if TRAVERSAL_SKIP_TYPES.include?(type)

      record_trigger(target, type, via, next_hop, path)
      key = [target, type]
      return if @visited.key?(key)

      @visited[key] = next_hop
      @queue << [key, next_hop, path + [target]]
    end

    def record_trigger(target, type, via, hop, path)
      kind = classify_trigger(type, via)
      return unless kind

      @found[[kind, target]] ||= Trigger.new(identifier: target, type: type, kind: kind, hop: hop, via_path: path)
    end

    def classify_trigger(type, via)
      return :job if via == 'job_enqueue'
      return :mailer if via == 'mailer_call' || (type == 'mailer' && via == 'code_reference')
      return :feature_flag if type == 'feature_flag' || via == 'feature_flag'

      nil
    end

    def collect_unit_flags
      Array(@unit.dig('metadata', 'feature_flags')).map(&:to_s).reject(&:empty?).each do |flag|
        @found[[:feature_flag, flag]] ||= Trigger.new(identifier: flag, type: 'feature_flag',
                                                      kind: :feature_flag, hop: 1, via_path: [])
      end
    end

    def kind_rank(kind) = { job: 0, mailer: 1, feature_flag: 2 }.fetch(kind, 3)
  end
end
