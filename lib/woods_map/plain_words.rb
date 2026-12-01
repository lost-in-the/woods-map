# frozen_string_literal: true

module WoodsMap
  # Plain words for raw vocabulary (docs/design/PRODUCT_LANGUAGE.md): each
  # mechanism Woods publishes as an edge's `via`, read as a verb between two
  # units ("PrintRun references PressBatch"), each traversal direction, and
  # each Trail warning rule. The raw value stays in the data, the filters and
  # the Mermaid text, which must match Woods' own diagram byte for byte; only
  # what a reader sees changes. A via that is not listed reads with spaces.
  module PlainWords
    VIA = {
      'belongs_to' => 'belongs to',
      'has_many' => 'has many',
      'has_one' => 'has one',
      'has_and_belongs_to_many' => 'has and belongs to many',
      'include' => 'includes',
      'extend' => 'extends',
      'code_reference' => 'references',
      'inheritance' => 'inherits from',
      'render' => 'renders',
      'view_render' => 'renders view',
      'link_to' => 'links to',
      'redirect_to' => 'redirects to',
      'form_action' => 'form posts to',
      'route_dispatch' => 'routes to',
      'job_enqueue' => 'enqueues',
      'mailer_call' => 'calls mailer',
      'mail_delivery' => 'sends mail',
      'deliver' => 'delivers',
      'test_coverage' => 'tests',
      'table' => 'stored in'
    }.freeze

    # The direction control: what the neighbourhood shows around the unit.
    DIRECTION = { 'both' => 'Both', 'dependents' => 'Used by', 'dependencies' => 'Uses' }.freeze

    # A Trail warning's chip, by its TrailFlags::RULES key, with the term Impact uses for a hub.
    TRAIL_FLAGS = {
      retry: 'No retry policy', rescue: 'No error handler', tx_enqueue: 'Enqueues in transaction',
      conditional_callback: 'Conditional callback',
      no_else: 'If without else', dynamic: 'Dynamic dispatch', ambiguous: 'Ambiguous call',
      cross_db: 'Cross-database link', hub: 'Widely used', ivar: 'Unassigned @variable'
    }.freeze

    module_function

    # @param via [String, nil] a published edge mechanism
    # @return [String] the mechanism as a reader names it
    def via(via)
      VIA.fetch(via.to_s) { via.to_s.tr('_', ' ') }
    end

    # @param direction [String, nil] both, dependents or dependencies
    # @return [String] the direction as its control names it
    def direction(direction)
      DIRECTION.fetch(direction.to_s, DIRECTION['both'])
    end

    # A unit's name where its type is already shown: a table reads without the identifier's
    # `table:` prefix. Links and data keep the identifier itself.
    #
    # @param identifier [String]
    # @param type [String, nil]
    # @return [String]
    def unit_name(identifier, type)
      type.to_s == 'database_table' ? identifier.to_s.delete_prefix('table:') : identifier.to_s
    end

    # @param rule [String] a value of WoodsMap::TrailFlags::RULES
    # @return [String] the warning's chip label
    def trail_flag(rule)
      TRAIL_FLAGS.fetch(TrailFlags::RULES.key(rule)) { rule.to_s }
    end
  end
end
