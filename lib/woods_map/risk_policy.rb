# frozen_string_literal: true

module WoodsMap
  # Shared risk thresholds, ordering and Rails-idiom filters consumed across
  # ImpactReview, ImpactRisks, TrailFlags, ErdFindings and Hotspots (#201).
  module RiskPolicy
    # Minimum direct dependents before raising a hub / key-unit notice.
    MIN_HUB_DEPENDENTS = 5

    # Canonical triage order for range-report risk kinds: behaviour and schema
    # changes first, then structural bridges ahead of dependency cycles.
    RANGE_TRIAGE_ORDER = %w[callback_side_effect_change callback schema migration security bridge cycle].freeze

    # Framework base classes and routing plumbing that should not be flagged as
    # untested key units or orphan deletion candidates.
    FRAMEWORK_IDENTIFIERS = %w[
      ApplicationRecord ApplicationController ApplicationJob ApplicationMailer
      ApplicationCable::Channel ApplicationCable::Connection config/routes.rb
    ].freeze

    FRAMEWORK_TYPES = %w[route_file].freeze
    FRAMEWORK_MOUNT_PATHS = %r{\A(?:/cable\b|/rails/|/up\z|/health\z)}
    FRAMEWORK_NAMESPACES = /\A(?:ActionCable|ActiveStorage|ActionMailbox|ActionText|Rails)::/
    PARAMS_GUARD = /\A!?\s*params\b/

    # The rule registry of B8-Impact-Risks: name, severity, what it needs, layer, and blocker.
    IMPACT_RULES = [
      ['callback enqueues inside transaction', 'blocking', 'callbacks.side_effects', 'resolved chain', nil],
      ['template reads an unassigned @variable', 'note', 'view instance_variables + action assigns', 'structural',
       'per-action facts'],
      ['job without retry touched', 'note', 'job retry_on / discard_on', 'job metadata', nil],
      ['key unit touched', 'note', 'graph_analysis.hubs', 'typed edges', nil],
      ['bridge touched', 'note', 'graph_analysis.bridges', 'typed edges', nil],
      ['cycle entered', 'note', 'graph_analysis.cycles', 'typed edges', nil],
      ['cross-database association added', 'blocking', 'association.through_db, both generations',
       'model metadata', 'a range'],
      ['callback side effect changed', 'note', 'callbacks.side_effects, both generations', 'resolved chain', 'a range'],
      ['filter chain changed', 'note', 'filters.applies_to, both generations', 'resolved chain', 'a range'],
      ['foreign key dropped', 'blocking', 'foreign_keys, both generations', 'model metadata', 'a range']
    ].freeze

    # What each layer of the index proves (B8-Impact-Unknown).
    IMPACT_LAYERS = [
      ['structural facts', 'the booted development environment that extracted gen %<gen>s',
       'another Rails env, a feature flag, a database-dependent column'],
      ['typed edges', 'a recorded dependency and its mechanism',
       'that changing the target breaks the source; code_reference edges are static reads'],
      ['static flows', 'operations in source order with async hops marked',
       'that the path ran; receiverless and dynamic calls stay unexpanded'],
      ['callback side effects', 'method-body analysis of symbol callbacks', 'proc and lambda callbacks, skipped'],
      ['history', 'commits on this branch, the recent ones per unit',
       'unmerged branches; older history once Woods records it'],
      ['test coverage', 'heuristic spec ↔ unit mapping', 'that the spec exercises the changed lines'],
      ['outside the index', '—',
       'runtime values, query plans, latency, authorization, rendered output, external services']
    ].freeze

    module_function

    # @param dependent_count [Integer, nil]
    # @return [Boolean] true when count is absent (unknown) or meets the hub floor
    def hub_significant?(dependent_count)
      dependent_count.nil? || dependent_count.to_i >= MIN_HUB_DEPENDENTS
    end

    # @param identifier [String]
    # @param type [String, nil]
    # @return [Boolean] whether the unit is framework plumbing rather than app domain code
    def framework_plumbing?(identifier, type = nil)
      id = identifier.to_s
      FRAMEWORK_IDENTIFIERS.include?(id) || FRAMEWORK_TYPES.include?(type.to_s) ||
        id.match?(FRAMEWORK_MOUNT_PATHS) || id.match?(FRAMEWORK_NAMESPACES)
    end

    # @param hub [Hash] a graph_analysis hub record
    # @return [Boolean] whether the hub should be omitted from untested-hub flags
    def skip_hub?(hub)
      framework_plumbing?(hub['identifier'], hub['type']) || !hub_significant?(hub['dependent_count'])
    end

    # @param condition [String, nil]
    # @return [Boolean] true for idiomatic request-param presence/filter guards
    def params_guard?(condition)
      condition.to_s.strip.match?(PARAMS_GUARD)
    end

    # Pre-commit model callbacks that enqueue background jobs or mailers inside
    # the database transaction (excluding commit and rollback callbacks).
    #
    # @param unit [Hash, nil] a model unit
    # @return [Array<Array(String, String, Array<String>)>] [cb_type, filter, async_targets]
    def tx_enqueue_callbacks(unit)
      return [] unless unit.is_a?(Hash)

      Array(unit.dig('metadata', 'callbacks')).filter_map do |cb|
        next unless cb.is_a?(Hash)

        cb_type = cb['type'].to_s
        next if cb_type.empty? || cb_type.include?('commit') || cb_type.include?('rollback')

        effects = cb['side_effects']
        next unless effects.is_a?(Hash)

        async = (Array(effects['jobs_enqueued']) + Array(effects['mailers_triggered'])).uniq
        [cb_type, cb['filter'].to_s, async] if async.any?
      end
    end
  end
end
