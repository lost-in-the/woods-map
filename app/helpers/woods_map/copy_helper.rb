# frozen_string_literal: true

module WoodsMap
  # The product vocabulary (docs/design/PRODUCT_LANGUAGE.md): one plain
  # term for each concept a reader meets, so views never show a raw report
  # enum or call `.tr('_', ' ')` on one. Every table here maps a value Woods
  # publishes to words that follow the language standard: short, active,
  # concrete, with no double negatives. A value that is not listed falls
  # back to its humanized form, never to its raw snake_case key.
  module CopyHelper
    # Coverage values of a range report, as a short phrase that reads inside
    # a sentence ("coverage: not checked").
    COVERAGE = {
      'complete' => 'complete',
      'partial' => 'partial',
      'bounded' => 'limited by depth',
      'not_computed' => 'not checked',
      'retained_payloads' => 'from saved snapshots',
      'snapshot_binding_unavailable' => 'snapshot not readable',
      'flow_index_unavailable' => 'no flow data in this snapshot',
      'expanded_membership_only' => 'saved flow members only'
    }.freeze

    # Why a report or a page has missing data: the kinds of a range report's
    # unknown records, as a short state that starts a row.
    UNKNOWN_REASONS = {
      'not_computed' => 'Not checked',
      'snapshot_binding_unavailable' => 'Snapshot not readable',
      'flow_index_unavailable' => 'No flow data in this snapshot',
      'expanded_membership_only' => 'Saved flow members only',
      'graph_unavailable' => 'No dependency graph in this snapshot',
      'graph_analysis_unavailable' => 'No graph analysis in this snapshot',
      'source_unavailable' => 'Source not saved in this snapshot',
      'instance_variable_mismatch_not_computed' => 'Instance variables not checked',
      'published_cycles_truncated' => 'Cycle list cut at its limit',
      'related_table_metadata_unavailable' => 'Table details missing',
      'related_witness_context_unavailable' => 'Dependency path details missing',
      'cross_database_binding_unavailable' => 'Link across databases not recorded',
      'ambiguous_cycle_binding' => 'Cycle matches more than one unit',
      'ambiguous_analysis_identity' => 'Analysis matches more than one unit',
      'ambiguous_weight' => 'Weight matches more than one unit',
      'contradictory_analysis_type' => 'Analysis gives two types for one unit',
      'structural_risk_evidence_invalid' => 'Warning evidence not readable',
      'unclassified_source' => 'Source change without a category',
      'unclassified_metadata' => 'Metadata change without a category',
      'node_budget' => 'Stopped at the unit limit',
      'edge_budget' => 'Stopped at the edge limit',
      'depth_limit' => 'Stopped at the depth limit'
    }.freeze

    # Risk kinds of a range report: the short warning label, and whether the
    # kind is a substantive behaviour or structure change (reviewed first) or
    # a reach notice (a hub, reviewed last).
    RISK_KINDS = {
      'callback_side_effect_change' => 'Callback change',
      'callback' => 'Callback change',
      'schema' => 'Schema change',
      'migration' => 'Migration',
      'security' => 'Security',
      'cycle' => 'Dependency cycle',
      'bridge' => 'Bridge',
      'hub' => 'Key unit'
    }.freeze

    # Freshness states of the index (Woods' quick source check).
    FRESHNESS = {
      'current' => 'up to date',
      'drifted' => 'files changed since snapshot',
      'stale' => 'snapshot is outdated',
      'unknown' => 'freshness not checked'
    }.freeze

    # Unit types as a reader names them. Types not listed read as their
    # humanized name ("job", "mailer").
    TYPE_LABELS = {
      'database_table' => 'table', 'database_view' => 'database view',
      'view_template' => 'view', 'view_component' => 'view component',
      'state_machine' => 'state machine', 'scheduled_job' => 'scheduled job',
      'action_cable_channel' => 'Action Cable channel', 'poro' => 'PORO',
      'caching' => 'cache usage', 'rails_source' => 'Rails source',
      'gem_source' => 'gem source', 'route_file' => 'routes file',
      'graphql_operation' => 'GraphQL operation', 'js_module' => 'JavaScript module',
      'test_mapping' => 'test', 'rake_task' => 'rake task',
      'external_consumer' => 'external consumer'
    }.freeze

    module_function

    # @param value [String, nil] a coverage value from a range report
    # @return [String] the value as a short phrase ("not recorded" when absent)
    def coverage_words(value)
      return 'not recorded' if value.blank?

      COVERAGE.fetch(value.to_s) { humanize_key(value) }
    end

    # @param kind [String, nil] the kind of an unknown record
    # @return [String] why the data is missing, as a short state
    def unknown_reason(kind)
      return 'Missing data' if kind.blank?

      UNKNOWN_REASONS.fetch(kind.to_s) { humanize_key(kind).capitalize }
    end

    # @param kind [String, nil] a risk record's kind
    # @return [String] the warning's short label
    def risk_label(kind)
      RISK_KINDS.fetch(kind.to_s) { humanize_key(kind).capitalize }
    end

    # The status chip kind of a risk row: substantive behaviour/schema/security
    # changes warn; structural/reach notices (hubs, cycles, bridges) stay neutral
    # so warning colour keeps single-meaning pop-out.
    #
    # @param kind [String] a risk record's kind
    # @return [Symbol] a StatusChip kind
    def risk_chip(kind)
      %w[hub cycle bridge].include?(kind.to_s) ? :idle : :warn
    end

    # Why a risk row needs review, in one or two short active sentences (Part 4, pattern 2).
    #
    # @param row [WoodsMap::ImpactRisks::Row]
    # @param changed [Array<Array(String, String)>, nil] the report's changed units, so a hub group can
    #   say how many of its hubs changed
    # @param affected [Array<Array(String, String)>, nil] the report's affected units
    # @return [String]
    def risk_reason(row, changed: nil, affected: nil)
      WoodsMap::RiskReasons.for(row, changed: changed, affected: affected)
    end

    # @param state [String, nil] a freshness state
    # @return [String] the state in plain words
    def freshness_state(state)
      FRESHNESS.fetch(state.to_s, FRESHNESS['unknown'])
    end

    # @param type [String, nil] a unit type
    # @param count [Integer, nil] pluralize for this count when given
    # @return [String] the type as a reader names it
    def type_label(type, count: nil)
      label = TYPE_LABELS.fetch(type.to_s) { humanize_key(type) }
      count.nil? ? label : label.pluralize(count.to_i)
    end

    # @param rule [String] a value of WoodsMap::TrailFlags::RULES
    # @return [String] the warning's chip label
    def trail_flag_label(rule)
      WoodsMap::PlainWords.trail_flag(rule)
    end

    # @param via [String, nil] a published edge mechanism
    # @return [String] the mechanism as a verb between two units (WoodsMap::PlainWords)
    def via_label(via)
      WoodsMap::PlainWords.via(via)
    end

    # @param key [String, Symbol, nil] a snake_case key
    # @return [String] the key with spaces, never the raw form
    def humanize_key(key)
      key.to_s.tr('_', ' ').squeeze(' ').strip
    end
  end
end
