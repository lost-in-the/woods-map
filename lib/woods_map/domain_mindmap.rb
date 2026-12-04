# frozen_string_literal: true

module WoodsMap
  # The Domains tab's mindmap (B6-Overview's overview diagrams, woods-map#5):
  # the system at the root, each published domain cluster (woods#799) on the
  # first ring with its hub first, and the cluster's members on the second.
  # When typed_members are published, members order by unit type (models,
  # controllers, services ahead of routes and templates) then weight so a
  # cluster shows what the domain is rather than alphabetical routes; long
  # clusters end in a count of the rest.
  class DomainMindmap
    # Members drawn per cluster before a count of the rest.
    MEMBERS = 8
    # Clusters drawn before the panel names the budget instead (R-4).
    CLUSTER_BUDGET = 30
    # Order that reveals what a domain owns (models, controllers, services, jobs)
    # ahead of verbose leaf types like routes, templates and docs.
    MEMBER_TYPE_ORDER = %w[
      model controller service job mailer concern component serializer state_machine
      graphql_type graphql_mutation graphql_resolver graphql_query policy form decorator
      presenter channel lib poro database_table migration view_template route doc
    ].freeze

    # @param clusters [Array<Hash>] `graph_analysis.json` `domain_clusters`
    # @param system_name [String]
    # @param weights [Hash{String => Numeric}] optional per-identifier weight (e.g. PageRank)
    def initialize(clusters, system_name:, weights: {})
      @clusters = Array(clusters)
      @system_name = system_name
      @weights = weights.is_a?(Hash) ? weights : {}
    end

    # @return [String] Mermaid mindmap text
    def mermaid
      lines = ['mindmap', "  root((#{text(@system_name)}))"]
      @clusters.each do |cluster|
        lines << "    #{text(cluster['name'])}"
        members(cluster).each { |member| lines << "      #{text(member)}" }
      end
      lines.join("\n")
    end

    # @return [String, nil] why the mindmap is not drawn, nil within the budget
    def refusal
      return nil if @clusters.size <= CLUSTER_BUDGET

      "#{@clusters.size} clusters is over the mindmap budget of #{CLUSTER_BUDGET}; the table below lists every one"
    end

    private

    def members(cluster)
      names = ordered_members(cluster)
      return names if names.size <= MEMBERS

      names.first(MEMBERS) + ["+#{names.size - MEMBERS} more"]
    end

    def ordered_members(cluster)
      hub = cluster['hub'].to_s
      typed = typed_members(cluster)
      return fallback_members(cluster, hub) if typed.empty?

      names = typed.sort_by { |member| member_sort_key(member, hub) }.pluck('identifier').map(&:to_s).uniq
      hub.empty? || names.include?(hub) ? names : [hub] + names
    end

    def typed_members(cluster)
      Array(cluster['typed_members']).select { |m| m.is_a?(Hash) && m['identifier'].present? }
    end

    def member_sort_key(member, hub)
      id = member['identifier'].to_s
      [id == hub ? 0 : 1, type_rank(member['type'].to_s), -@weights.fetch(id, 0).to_f, id]
    end

    def fallback_members(cluster, hub)
      names = Array(cluster['members']).map(&:to_s)
      ([hub] + (names - [hub])).reject(&:empty?).uniq
    end

    def type_rank(type)
      MEMBER_TYPE_ORDER.index(type) || MEMBER_TYPE_ORDER.size
    end

    # Mindmap text: shape brackets and parentheses would open a node shape.
    def text(value)
      value.to_s.gsub(/[()\[\]{}"]/, ' ').squeeze(' ').strip.presence || '?'
    end
  end
end
