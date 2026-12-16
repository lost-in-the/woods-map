# frozen_string_literal: true

RSpec.describe WoodsMap::SchemaFacts do
  def model_unit(id, table:, db: nil, associations: [])
    meta = { 'table_name' => table, 'associations' => associations }
    meta['database'] = db if db
    { 'identifier' => id, 'type' => 'model', 'metadata' => meta }
  end

  def table_unit(id, table:, db: nil, **opts)
    meta = { 'table_name' => table, 'foreign_keys' => opts.fetch(:foreign_keys, []),
             'model_less' => opts.fetch(:model_less, false) }
    meta['database'] = db if db
    meta['model'] = opts[:model] if opts[:model]
    { 'identifier' => id, 'type' => 'database_table', 'metadata' => meta }
  end

  def fk(column, to_table)
    { 'column' => column, 'to_table' => to_table }
  end

  def build_repo(tables:, models:)
    table_map = tables.index_by { |u| u['identifier'] }
    model_map = models.index_by { |u| u['identifier'] }
    model_tables = models.to_h { |m| [m['identifier'], m.dig('metadata', 'table_name')] }
    repo = Object.new
    repo.define_singleton_method(:units) do |type: nil|
      (type == 'database_table' ? tables : models).map { |u| { 'identifier' => u['identifier'] } }
    end
    repo.define_singleton_method(:read_unit_uncached) do |id, type: nil|
      type == 'database_table' ? table_map[id] : model_map[id]
    end
    repo.define_singleton_method(:unit) { |id, type: nil| read_unit_uncached(id, type: type) }
    repo.define_singleton_method(:graph_analysis) { {} }
    repo.define_singleton_method(:model_tables) { model_tables }
    repo
  end

  def incoming_fk_fact(repo, unit)
    WoodsMap::SchemaView.for(repo, unit).facts.to_h { |k, v, _| [k, v] }['incoming FK without association']
  end

  def projected_incoming_fk_fact(unit, projection)
    view = WoodsMap::SchemaView.new(unit, all_incoming_fks: projection.incoming_fks, fk_projection: projection)
    view.facts.to_h { |k, v, _| [k, v] }['incoming FK without association']
  end

  describe 'multi-database SchemaView.for isolation' do
    let(:primary_event) { model_unit('Event', table: 'events', db: 'primary') }
    let(:billing_event) { model_unit('Billing::Event', table: 'events', db: 'billing') }
    let(:primary_events_table) { table_unit('table:primary.events', table: 'events', db: 'primary', model: 'Event') }
    let(:billing_events_table) do
      table_unit('table:billing.events', table: 'events', db: 'billing', model: 'Billing::Event')
    end
    let(:billing_deliveries_table) do
      table_unit('table:billing.deliveries', table: 'deliveries', db: 'billing',
                                             model: 'Billing::Delivery', foreign_keys: [fk('event_id', 'events')])
    end

    it 'reports billing.deliveries FK on billing.events and never on primary.events in both table orders' do
      models = [primary_event, billing_event, model_unit('Billing::Delivery', table: 'deliveries', db: 'billing')]
      forward = build_repo(tables: [primary_events_table, billing_events_table, billing_deliveries_table],
                           models: models)
      reversed = build_repo(tables: [billing_deliveries_table, billing_events_table, primary_events_table],
                            models: models)

      expect(incoming_fk_fact(forward, billing_event)).to eq('billing.deliveries.event_id → billing.events')
      expect(incoming_fk_fact(forward, primary_event)).to eq('none')
      expect(incoming_fk_fact(reversed, billing_event)).to eq('billing.deliveries.event_id → billing.events')
      expect(incoming_fk_fact(reversed, primary_event)).to eq('none')
    end

    it 'isolates database_table pages for billing.events and primary.events through SchemaView.for' do
      models = [primary_event, billing_event, model_unit('Billing::Delivery', table: 'deliveries', db: 'billing')]
      repo = build_repo(tables: [primary_events_table, billing_events_table, billing_deliveries_table], models: models)

      expect(incoming_fk_fact(repo, billing_events_table)).to eq('billing.deliveries.event_id → billing.events')
      expect(incoming_fk_fact(repo, primary_events_table)).to eq('none')
    end
  end

  describe 'qualified has_many and has_one association suppression' do
    let(:primary_delivery) { model_unit('Delivery', table: 'deliveries', db: 'primary') }
    let(:billing_delivery) { model_unit('Billing::Delivery', table: 'deliveries', db: 'billing') }
    let(:tables) do
      [
        table_unit('table:primary.events', table: 'events', db: 'primary', model: 'Event'),
        table_unit('table:billing.events', table: 'events', db: 'billing', model: 'Billing::Event'),
        table_unit('table:billing.deliveries', table: 'deliveries', db: 'billing',
                                               model: 'Billing::Delivery', foreign_keys: [fk('event_id', 'events')])
      ]
    end

    it 'does not let a primary has_many target hide a billing incoming FK' do
      assoc = { 'type' => 'has_many', 'name' => 'deliveries', 'target' => 'Delivery', 'foreign_key' => 'event_id' }
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing', associations: [assoc])
      repo = build_repo(tables: tables, models: [billing_event, primary_delivery, billing_delivery])

      expect(incoming_fk_fact(repo, billing_event)).to eq('billing.deliveries.event_id → billing.events')
    end

    it 'suppresses a billing incoming FK when has_many resolves to the billing target' do
      assoc = { 'type' => 'has_many', 'name' => 'deliveries', 'target' => 'Billing::Delivery',
                'foreign_key' => 'event_id' }
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing', associations: [assoc])
      repo = build_repo(tables: tables, models: [billing_event, primary_delivery, billing_delivery])

      expect(incoming_fk_fact(repo, billing_event)).to eq('none')
    end

    it 'applies database-qualified matching to has_one associations' do
      wrong = { 'type' => 'has_one', 'name' => 'delivery', 'target' => 'Delivery', 'foreign_key' => 'event_id' }
      right = { 'type' => 'has_one', 'name' => 'delivery', 'target' => 'Billing::Delivery',
                'foreign_key' => 'event_id' }
      wrong_event = model_unit('Billing::Event', table: 'events', db: 'billing', associations: [wrong])
      right_event = model_unit('Billing::Event', table: 'events', db: 'billing', associations: [right])
      wrong_repo = build_repo(tables: tables, models: [wrong_event, primary_delivery, billing_delivery])
      right_repo = build_repo(tables: tables, models: [right_event, primary_delivery, billing_delivery])

      expect(incoming_fk_fact(wrong_repo, wrong_event)).to eq('billing.deliveries.event_id → billing.events')
      expect(incoming_fk_fact(right_repo, right_event)).to eq('none')
    end

    it 'does not suppress when association to_db conflicts with the target model database' do
      assoc = { 'type' => 'has_many', 'name' => 'deliveries', 'target' => 'Billing::Delivery',
                'foreign_key' => 'event_id', 'to_db' => 'primary' }
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing', associations: [assoc])
      repo = build_repo(tables: tables, models: [billing_event, primary_delivery, billing_delivery])

      expect(incoming_fk_fact(repo, billing_event)).to eq('billing.deliveries.event_id → billing.events')
    end
  end

  describe 'ambiguous and missing identity fail closed' do
    it 'marks a target page unknown when database identity is missing in a multi-database schema' do
      unqualified = model_unit('UnqualifiedEvent', table: 'events')
      billing_table = table_unit('table:billing.events', table: 'events', db: 'billing', model: 'Billing::Event')
      repo = build_repo(tables: [billing_table], models: [unqualified])

      expect(incoming_fk_fact(repo, unqualified)).to eq('unknown (database identity unavailable)')
    end

    it 'omits FKs from a source table whose database is missing in a multi-database schema' do
      primary_event = model_unit('Event', table: 'events', db: 'primary')
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing')
      mystery = table_unit('table:mystery.deliveries', table: 'deliveries', foreign_keys: [fk('event_id', 'events')])
      tables = [table_unit('table:primary.events', table: 'events', db: 'primary'),
                table_unit('table:billing.events', table: 'events', db: 'billing'), mystery]
      repo = build_repo(tables: tables, models: [primary_event, billing_event])

      expect(incoming_fk_fact(repo, primary_event)).to eq('none')
      expect(incoming_fk_fact(repo, billing_event)).to eq('none')
    end

    it 'marks a target page unknown on duplicate same-database tables in either order' do
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing')
      dup_a = table_unit('table:billing.events.a', table: 'events', db: 'billing')
      dup_b = table_unit('table:billing.events.b', table: 'events', db: 'billing')
      repo_ab = build_repo(tables: [dup_a, dup_b], models: [billing_event])
      repo_ba = build_repo(tables: [dup_b, dup_a], models: [billing_event])

      expect(incoming_fk_fact(repo_ab, billing_event)).to eq('unknown (ambiguous table identity)')
      expect(incoming_fk_fact(repo_ba, billing_event)).to eq('unknown (ambiguous table identity)')
    end

    it 'does not pick first or last for duplicate source tables regardless of order' do
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing')
      events_table = table_unit('table:billing.events', table: 'events', db: 'billing')
      with_fk = table_unit('table:billing.deliveries.a', table: 'deliveries', db: 'billing',
                                                         foreign_keys: [fk('event_id', 'events')])
      without_fk = table_unit('table:billing.deliveries.b', table: 'deliveries', db: 'billing')
      repo_ab = build_repo(tables: [events_table, with_fk, without_fk], models: [billing_event])
      repo_ba = build_repo(tables: [events_table, without_fk, with_fk], models: [billing_event])

      expect(incoming_fk_fact(repo_ab, billing_event)).to eq('none')
      expect(incoming_fk_fact(repo_ba, billing_event)).to eq('none')
    end

    it 'does not let duplicate same-identifier models suppress an incoming FK in either order' do
      assoc = { 'type' => 'has_many', 'name' => 'deliveries', 'target' => 'Delivery', 'foreign_key' => 'event_id' }
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing', associations: [assoc])
      dup_primary = model_unit('Delivery', table: 'deliveries', db: 'primary')
      dup_billing = model_unit('Delivery', table: 'deliveries', db: 'billing')
      tables = [table_unit('table:billing.deliveries', table: 'deliveries', db: 'billing',
                                                       foreign_keys: [fk('event_id', 'events')])]
      proj_pb = WoodsMap::SchemaFkIdentity.from_units(tables: tables, models: [dup_primary, dup_billing])
      proj_bp = WoodsMap::SchemaFkIdentity.from_units(tables: tables, models: [dup_billing, dup_primary])

      expect(projected_incoming_fk_fact(billing_event, proj_pb)).to eq('billing.deliveries.event_id → billing.events')
      expect(projected_incoming_fk_fact(billing_event, proj_bp)).to eq('billing.deliveries.event_id → billing.events')
    end

    it 'marks a database_table page unknown when table and owning model databases conflict' do
      primary_model = model_unit('Event', table: 'events', db: 'primary')
      billing_table = table_unit('table:billing.events', table: 'events', db: 'billing', model: 'Event')
      repo = build_repo(tables: [billing_table], models: [primary_model])

      expect(incoming_fk_fact(repo, billing_table)).to eq('unknown (conflicting database identity)')
    end
  end

  describe 'single-database compatibility, unmodelled tables, and legacy constructors' do
    it 'keeps bare incoming FK formatting and suppression on a single-database primary schema' do
      deliveries_table = table_unit('table:deliveries', table: 'deliveries', model: 'Delivery',
                                                        foreign_keys: [fk('event_id', 'events')])
      delivery = model_unit('Delivery', table: 'deliveries')
      unmapped = model_unit('Event', table: 'events')
      assoc = { 'type' => 'has_many', 'name' => 'deliveries', 'target' => 'Delivery', 'foreign_key' => 'event_id' }
      mapped = model_unit('Event', table: 'events', associations: [assoc])

      expect(incoming_fk_fact(build_repo(tables: [deliveries_table], models: [unmapped, delivery]), unmapped))
        .to eq('deliveries.event_id → events')
      expect(incoming_fk_fact(build_repo(tables: [deliveries_table], models: [mapped, delivery]), mapped))
        .to eq('none')
    end

    it 'keeps unmodelled database_table units not applicable even when incoming FKs exist' do
      unmodelled = table_unit('table:billing.events', table: 'events', db: 'billing', model_less: true)
      deliveries = table_unit('table:billing.deliveries', table: 'deliveries', db: 'billing',
                                                          foreign_keys: [fk('event_id', 'events')])
      repo = build_repo(tables: [unmodelled, deliveries], models: [])

      expect(incoming_fk_fact(repo, unmodelled)).to eq('not applicable (unmodelled table)')
    end

    it 'refuses to attach legacy unqualified Erd::Relation records to a non-primary database' do
      billing_event = model_unit('Billing::Event', table: 'events', db: 'billing')
      legacy_fk = WoodsMap::Erd::Relation.new(from: 'deliveries', column: 'event_id', to: 'events', enforced: true)
      facts = WoodsMap::SchemaView.new(billing_event, all_incoming_fks: [legacy_fk]).facts.to_h { |k, v, _| [k, v] }

      expect(facts['incoming FK without association']).to eq('none')
    end

    it 'preserves standalone legacy primary FKs when only a foreign through association names another DB' do
      assocs = [{ 'type' => 'has_many', 'name' => 'comments', 'target' => 'Comment', 'foreign_key' => 'article_id' },
                { 'type' => 'has_many', 'name' => 'analytics_events', 'target' => 'AnalyticsEvent',
                  'through' => 'links', 'from_db' => 'primary', 'to_db' => 'analytics' }]
      article = model_unit('Article', table: 'articles', associations: assocs)
      legacy_fks = [
        WoodsMap::Erd::Relation.new(from: 'comments', column: 'article_id', to: 'articles', enforced: true),
        WoodsMap::Erd::Relation.new(from: 'engagement_events', column: 'article_id', to: 'articles', enforced: true)
      ]
      view = WoodsMap::SchemaView.new(article, tables: { 'Comment' => 'comments' }, all_incoming_fks: legacy_fks)

      expect(view.facts.to_h { |k, v, _| [k, v] }['incoming FK without association'])
        .to eq('engagement_events.article_id → articles')
    end

    it 'still fails closed in standalone mode when qualified multi-DB FKs lack owner database identity' do
      unqualified = model_unit('Event', table: 'events')
      qualified_fk = WoodsMap::SchemaFkIdentity::QualifiedFk.new(
        from_db: 'billing', from_table: 'deliveries', column: 'event_id',
        to_db: 'billing', to_table: 'events', enforced: true
      )
      facts = WoodsMap::SchemaView.new(unqualified, all_incoming_fks: [qualified_fk]).facts.to_h { |k, v, _| [k, v] }

      expect(facts['incoming FK without association']).to eq('unknown (database identity unavailable)')
    end
  end
end
