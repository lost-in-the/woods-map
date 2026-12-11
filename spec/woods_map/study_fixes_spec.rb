# frozen_string_literal: true

RSpec.describe 'Blind usability study fixes', type: :request do
  describe 'ERD severity consistency and focus preservation' do
    before { WoodsMap::Erd.reset! }

    it 'renders focus banner and matching blocking severity in the chunk table' do
      get '/woods/erd', params: { focus: 'relationships' }
      page = html_response_document
      expect(page.at_css('.banner.risk').text).to include('Focused on relationships')
      expect(page.at_css('tr#table-relationships').css('.status-chip.is-failed').map(&:text)).to include('Blocking')
    end

    it 'preserves focus on column toggles and keeps Mermaid export on the diagram panel' do
      get '/woods/erd', params: { focus: 'relationships' }
      page = html_response_document
      expect(page.css('[aria-label="columns"] a').pluck('href')).to all(include('focus=relationships'))
      expect([page.at_css('.ident button.primary'), page.at_css('.dia .dh .tools details.dia-export')])
        .to match([be_nil, be_present])
    end
  end

  describe 'database_table unit redirect to Schema' do
    it 'redirects /units/database_table/:id directly to /schema preserving ?since=' do
      get '/woods/units/database_table/table:users', params: { since: 'gen:1' }
      expect(response).to redirect_to('/woods/units/database_table/table:users/schema?since=gen%3A1')
    end
  end

  describe 'SchemaView empty entity fallback' do
    let(:table_unit) do
      {
        'identifier' => 'table:print_runs',
        'type' => 'database_table',
        'metadata' => {
          'columns' => [{ 'name' => 'id', 'type' => 'integer' }],
          'foreign_keys' => [{ 'column' => 'manuscript_id', 'to_table' => 'manuscripts' }]
        }
      }
    end

    it 'draws valid foreign-key edges from the table identifier when metadata lacks table_name' do
      view = WoodsMap::SchemaView.new(table_unit)
      expect(view.table_name).to eq('print_runs')
      expect(view.local_mermaid).to include('"print_runs" }o--|| "manuscripts" : "manuscript_id"')
      expect(view.local_mermaid).not_to include('"" }o--||')
    end
  end

  describe 'UnitPage and UnitFacts column count consistency' do
    let(:table_unit) do
      {
        'identifier' => 'table:print_runs',
        'type' => 'database_table',
        'metadata' => {
          'table_name' => 'print_runs',
          'columns' => [{ 'name' => 'id' }, { 'name' => 'title' }],
          'indexes' => [{ 'name' => 'idx_1', 'columns' => ['title'] }]
        }
      }
    end
    let(:model_unit) do
      { 'identifier' => 'PrintRun', 'type' => 'model', 'metadata' => { 'table_name' => 'print_runs' } }
    end

    it 'never renders a leading comma when model column_count is absent and reads table columns' do
      repo = instance_double(WoodsMap::Repository, graph: {}, graph_analysis: {}, git_commits: nil)
      allow(repo).to receive(:unit).with('table:print_runs', type: 'database_table').and_return(table_unit)

      model_tile = WoodsMap::UnitPage.new(repo, model_unit).tiles.find { |t| t[:eyebrow] == 'Table' }
      expect(model_tile[:rows]).to include(['columns', '2, 1 index'])
      expect(WoodsMap::UnitFacts.new(table_unit).tile[:rows]).to include(%w[columns 2])
    end
  end

  describe 'LifecycleBuilder dot-notation calls and mailer async hops' do
    let(:flow) do
      {
        source: 'precomputed',
        steps: [
          {
            unit: 'DispatchPressJob#perform',
            type: 'job',
            operations: [
              {
                type: :conditional,
                condition: 'run.rush?',
                then_ops: [{ type: :call, target: 'Fulfillment::Dispatch', method: 'submit_batch' }]
              },
              {
                type: :async,
                target: 'AuthorMailer',
                method: 'proof_ready.deliver_later',
                mailer_action: 'AuthorMailer#proof_ready'
              }
            ]
          },
          { unit: 'Fulfillment::Dispatch.submit_batch', type: 'service', operations: [] },
          { unit: 'AuthorMailer#proof_ready', type: 'mailer', operations: [] }
        ]
      }
    end

    it 'splits singleton service calls, preserves caller process, and names mailer hops by action' do
      repo = instance_double(WoodsMap::Repository, graph: {}, edges_from: [])
      allow(repo).to receive_messages(graph_node: nil, unit: nil, flow: flow)

      lifecycle = WoodsMap::LifecycleBuilder.new(repo, 'DispatchPressJob#perform', hops: 2)
      service_step = lifecycle.steps.find { |s| s.label == 'Fulfillment::Dispatch.submit_batch' }
      mailer_step = lifecycle.steps.find { |s| s.label == 'AuthorMailer#proof_ready' }

      expect([service_step.process, service_step.identity]).to eq([0, %w[Fulfillment::Dispatch service]])
      expect([mailer_step.process, mailer_step.hop.label]).to eq([1, 'AuthorMailer#proof_ready'])
    end
  end

  describe 'Neighbourhood type_counts' do
    let(:graph) do
      {
        'nodes' => {
          'PrintRun' => { 'type' => 'model' },
          'PressBatch' => { 'type' => 'model' },
          'DispatchPressJob' => { 'type' => 'job' }
        },
        'edges' => {
          'PrintRun' => [
            { 'target' => 'PressBatch', 'type' => 'model', 'via' => 'has_many' },
            { 'target' => 'DispatchPressJob', 'type' => 'job', 'via' => 'job_enqueue' }
          ],
          'PressBatch' => [{ 'target' => 'PrintRun', 'type' => 'model', 'via' => 'belongs_to' }]
        },
        'reverse_via' => {
          'PrintRun' => [
            { 'source' => 'PressBatch', 'source_type' => 'model', 'type' => 'model', 'via' => 'belongs_to' }
          ]
        }
      }
    end

    it 'counts distinct typed units rather than double-counting edge endpoints' do
      repo = instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {})
      allow(repo).to receive(:graph_node) { |id, **| graph['nodes'][id] }

      neighbourhood = WoodsMap::Neighbourhood.new(repo, 'PrintRun', type: 'model', depth: 1)
      expect(neighbourhood.type_counts).to eq('job' => 1, 'model' => 2)
    end
  end

  describe 'host-app compatibility', type: :request do
    it 'emits an inline SVG favicon and discards Rack::MiniProfiler on engine responses' do
      profiler = Class.new { def self.discard_results; end }
      stub_const('Rack::MiniProfiler', profiler)
      allow(profiler).to receive(:discard_results)

      get '/woods'

      expect(profiler).to have_received(:discard_results)
      expect(response.body).to include('<link rel="icon" type="image/svg+xml" href="data:image/svg+xml,')
    end

    it 'renders the skip link and global Display & accessibility dialog' do
      get '/woods'

      expect(response.body).to include('class="skip-link" href="#main-content"')
      expect(response.body).to include('id="wm-display"')
      expect(response.body).to include('id="wm-display-status"')
    end

    it 'normalizes canonical table: focus prefix on ERD' do
      get '/woods/erd', params: { focus: 'table:users' }

      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include('Table table:users is not')
    end
  end
end
