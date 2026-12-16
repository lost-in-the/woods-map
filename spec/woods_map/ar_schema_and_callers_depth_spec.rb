# frozen_string_literal: true

RSpec.describe 'ActiveRecord delete cascades, incoming DB FKs, index/cross-DB fidelity, and method callers (#204)',
               type: :request do
  describe 'Model SchemaView incoming FKs, cross_db precedence, composite/partial indexes, and scoping' do
    let(:article_model) do
      { 'identifier' => 'Article', 'type' => 'model',
        'metadata' => { 'table_name' => 'articles',
                        'associations' => [
                          { 'type' => 'has_many', 'name' => 'comments', 'target' => 'Comment',
                            'foreign_key' => 'article_id' },
                          { 'type' => 'has_many', 'name' => 'analytics_events', 'target' => 'AnalyticsEvent',
                            'through' => 'links', 'from_db' => 'primary', 'to_db' => 'analytics' }
                        ] } }
    end

    it 'surfaces unmapped incoming DB FKs, checks cross_db before through:, and omits global unmodelled_tables' do
      incoming_fks = [
        WoodsMap::Erd::Relation.new(from: 'comments', column: 'article_id', to: 'articles', enforced: true),
        WoodsMap::Erd::Relation.new(from: 'engagement_events', column: 'article_id', to: 'articles', enforced: true)
      ]
      view = WoodsMap::SchemaView.new(article_model, graph_analysis: { 'unmodelled_tables' => ['legacy_jobs'] },
                                                     tables: { 'Comment' => 'comments' },
                                                     all_incoming_fks: incoming_fks)
      facts = view.facts.to_h { |k, v, _| [k, v] }
      expect(facts['incoming FK without association']).to eq('engagement_events.article_id → articles')
      expect(facts).not_to have_key('unmodelled tables')
      expect(view.associations.find { |a| a.name == 'analytics_events' }.enforced)
        .to include('cross-database', 'disable_joins')
    end

    it 'reports composite column order, non-leading position, and partial where predicates in index_for' do
      model = { 'identifier' => 'Order', 'type' => 'model',
                'metadata' => { 'table_name' => 'orders', 'columns' => [
                  { 'name' => 'account_id', 'type' => 'integer' },
                  { 'name' => 'status', 'type' => 'string' }
                ] } }
      table = { 'metadata' => { 'indexes' => [
        { 'name' => 'idx_orders_acct_status', 'columns' => %w[account_id status], 'unique' => true,
          'where' => 'deleted_at IS NULL' }
      ] } }
      cols = WoodsMap::SchemaView.new(model, table: table).columns.index_by(&:name)
      expect(cols['account_id'].index).to include('(account_id, status)', 'unique', 'where deleted_at IS NULL')
      expect(cols['status'].index).to include('non-leading', '(account_id, status)')
    end
  end

  describe 'Lifecycle destroy cascades and Marginalia accuracy' do
    it 'exposes dependent: delete cascades on Lifecycle and renders them on ?event=destroy' do
      get '/woods/units/model/User/lifecycle', params: { event: 'destroy' }
      doc = response.parsed_body
      expect(doc.text).to include('Association delete cascades', 'microposts', 'destroy')
    end

    it 'shows FK / no FK on has_many marginalia and avoids mismatched validation line/validator totals' do
      WoodsMap::Repository.open(FIXTURE_INDEX) do |repo|
        unit = repo.unit('User', type: 'model')
        table = repo.unit('table:users', type: 'database_table')
        lifecycle = WoodsMap::Lifecycle.new(unit)
        margin = WoodsMap::Marginalia.new(unit, lifecycle: lifecycle, table: table, repository: repo)

        has_many_note = margin.for_line('  has_many :microposts, dependent: :destroy')
        expect(has_many_note.text).to include('FK')

        val_note = margin.for_line('  validates :email, presence: true, uniqueness: true')
        expect(val_note.text).not_to match(/validation \d+ of \d+/)
        expect(val_note.text).to include('validation')
      end
    end
  end

  describe 'BlastRadius method-level callers' do
    it 'surfaces called methods from Callers on direct dependent rows when available' do
      callers = WoodsMap::Callers.new(
        %w[User model] => [
          WoodsMap::Callers::Call.new(caller: 'UsersController', caller_type: 'controller',
                                      method: 'activate!', line: 12, confidence: 'verified')
        ]
      )
      allow(WoodsMap::Callers).to receive(:for).and_return(callers)

      get '/woods/impact', params: { focus: 'User', depth: 1, lens: 'changed' }
      expect(response.body).to include('activate!')
    end
  end
end
