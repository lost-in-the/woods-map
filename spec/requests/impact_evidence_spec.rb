# frozen_string_literal: true

require 'spec_helper'

# Synthetic request contract regressions for pre-change Tests, Risks, Flows,
# hypothetical-vs-delta separation, and range population / dependency-only labels.
RSpec.describe 'Impact evidence request contracts (synthetic)', type: :request do
  def doc
    html_response_document
  end

  describe 'pre-change Tests and Risks with hub mediation and missing entry-point coverage' do
    let(:graph) do
      {
        'nodes' => {
          'BillingService' => { 'type' => 'service' },
          'Account' => { 'type' => 'model' },
          'BillingController' => { 'type' => 'controller' },
          'NotifyJob' => { 'type' => 'job' },
          'spec/services/billing_service_spec.rb' => { 'type' => 'test_mapping' },
          'spec/jobs/notify_job_spec.rb' => { 'type' => 'test_mapping' }
        },
        'reverse_via' => {
          'BillingService' => [
            { 'source' => 'Account', 'source_type' => 'model', 'via' => 'code_reference' },
            { 'source' => 'BillingController', 'source_type' => 'controller', 'via' => 'code_reference' },
            { 'source' => 'spec/services/billing_service_spec.rb', 'source_type' => 'test_mapping',
              'via' => 'test_coverage' }
          ],
          'Account' => [
            { 'source' => 'NotifyJob', 'source_type' => 'job', 'via' => 'job_enqueue' }
          ],
          'NotifyJob' => [
            { 'source' => 'spec/jobs/notify_job_spec.rb', 'source_type' => 'test_mapping', 'via' => 'test_coverage' }
          ]
        },
        'pagerank' => { 'Account' => 0.4, 'BillingService' => 0.1 }
      }
    end
    let(:analysis) do
      { 'hubs' => [{ 'identifier' => 'Account', 'dependent_count' => 42 }] }
    end
    let(:notify_job_unit) do
      { 'identifier' => 'NotifyJob', 'type' => 'job', 'metadata' => { 'retry_on' => [], 'discard_on' => [] } }
    end
    let(:repository) do
      repo = instance_double(
        WoodsMap::Repository,
        graph: graph,
        graph_analysis: analysis,
        generation_number: 1,
        generation_key: ['synthetic-hub-evidence', 1],
        generation_facts: { 'generation' => 1 },
        build_comparison: Woods::BuildIdentity.compare({}),
        status: { 'total_units' => graph['nodes'].size, 'generation' => 1 },
        manifest: { 'total_units' => graph['nodes'].size },
        freshness: { 'state' => 'current' },
        flow_failures: [],
        flows_state: :absent,
        flow_entry_points: nil,
        units_with: nil,
        generations: [1],
        retention: WoodsMap::Retention.new(:available, [])
      )
      allow(repo).to receive(:unit) { |id, type: nil| id == 'NotifyJob' && type == 'job' ? notify_job_unit : nil }
      allow(repo).to receive(:graph_node) { |id, type: nil|
        node = graph['nodes'][id.to_s]
        node && (type.nil? || node['type'] == type.to_s) ? node : nil
      }
      allow(repo).to receive(:identifier_index).and_return({})
      repo
    end

    before do
      allow(WoodsMap::Repository).to receive(:open).and_yield(repository)
    end

    it 'separates direct from hub-mediated tests with hub evidence and exposes unmapped entry points' do
      get '/woods/impact', params: { focus: 'BillingService', depth: 2, lens: 'tests' }
      expect(response).to have_http_status(:ok)
      direct_text = doc.at_css('table[aria-label="Mapped tests"]').text
      expect(direct_text).to include('spec/services/billing_service_spec.rb')
        .and not_include('spec/jobs/notify_job_spec.rb')
      expect(doc.at_css('details.impact-fold').text)
        .to include('spec/jobs/notify_job_spec.rb', 'Account', '42 dependents by identifier')
      expect(doc.text).to include('BillingController', 'Unmapped does not prove untested')
    end

    it 'labels hub-mediated warnings with actual hub evidence and supports collapsing' do
      get '/woods/impact', params: { focus: 'BillingService', depth: 2, lens: 'risks' }
      expect(response).to have_http_status(:ok)
      expect(doc.at_css('details.impact-fold')&.text)
        .to include('NotifyJob', 'Account', '42 dependents by identifier')
      expect(doc.at_css('a[href*="mediated=hide"]')).not_to be_nil
    end

    it 'filters hub-mediated warnings when mediated=hide is selected' do
      get '/woods/impact', params: { focus: 'BillingService', depth: 2, lens: 'risks', mediated: 'hide' }
      expect(response).to have_http_status(:ok)
      expect(doc.at_css('details.impact-fold')).to be_nil
      expect(doc.text).to include('1 key-unit-mediated warning hidden')
    end

    it 'separates hypothetical reach in one snapshot from snapshot deltas' do
      get '/woods/impact', params: { focus: 'BillingService', depth: 2 }
      expect(response).to have_http_status(:ok)
      expect(doc.at_css('.impact-note').text).to include('Hypothetical reach in one snapshot', 'gen 1')
    end
  end

  describe 'pre-change Flows structured route links and zero-count consistency' do
    let(:graph) do
      {
        'nodes' => {
          'Invoice' => { 'type' => 'model' },
          'InvoicesController' => { 'type' => 'controller' },
          'GET /invoices' => { 'type' => 'route' }
        },
        'reverse_via' => {
          'Invoice' => [
            { 'source' => 'InvoicesController', 'source_type' => 'controller', 'via' => 'code_reference' }
          ],
          'InvoicesController' => [
            { 'source' => 'GET /invoices', 'source_type' => 'route', 'via' => 'route_dispatch' }
          ]
        },
        'pagerank' => {}
      }
    end
    let(:repository) do
      repo = instance_double(
        WoodsMap::Repository,
        graph: graph,
        graph_analysis: {},
        generation_number: 1,
        generation_key: ['synthetic-flows-routes', 1],
        generation_facts: { 'generation' => 1 },
        build_comparison: Woods::BuildIdentity.compare({}),
        status: { 'total_units' => graph['nodes'].size, 'generation' => 1 },
        manifest: { 'total_units' => graph['nodes'].size },
        freshness: { 'state' => 'current' },
        flow_failures: [],
        flows_state: :available,
        flow_entry_points: [],
        units_with: nil,
        generations: [1],
        retention: WoodsMap::Retention.new(:available, [])
      )
      allow(repo).to receive_messages(unit: nil, identifier_index: {})
      allow(repo).to receive(:graph_node) { |id, type: nil|
        node = graph['nodes'][id.to_s]
        node && (type.nil? || node['type'] == type.to_s) ? node : nil
      }
      repo
    end

    before { allow(WoodsMap::Repository).to receive(:open).and_yield(repository) }

    it 'renders structured route and source links without zero-count contradiction when precomputed flows are empty' do
      get '/woods/impact', params: { focus: 'Invoice', depth: 2, lens: 'flows' }
      expect(response).to have_http_status(:ok)
      heading = doc.at_css('#fl').text.squish
      expect(heading).to include('0 precomputed flows', '1 route in reach').and not_include('0 through the focus')
      routes_box = doc.at_css('.impact-routes')
      expect(routes_box.css('a').map { |a| [a.text, a['href']] }).to include(
        ['GET /invoices', a_string_including('/woods/units/route/')],
        ['InvoicesController', a_string_including('/woods/units/controller/InvoicesController')]
      )
    end
  end

  describe 'range mode population overlap and dependency-only change labeling' do
    let(:spec_records) do
      (1..9).map do |i|
        { 'identifier' => "spec/models/order_#{i}_spec.rb", 'type' => 'test_mapping',
          'distance' => 1, 'endpoint' => 'to', 'generation' => 1 }
      end
    end
    let(:report_data) do
      {
        'schema_version' => 1,
        'range' => { 'from' => { 'generation' => 1 }, 'to' => { 'generation' => 1 } },
        'parameters' => { 'depth' => 2 },
        'changed' => [
          { 'identifier' => 'User', 'type' => 'model', 'status' => 'modified', 'facets' => ['source'],
            'source_changes' => { 'hunks' => [], 'added_lines' => 2, 'removed_lines' => 0 } },
          { 'identifier' => 'Micropost', 'type' => 'model', 'status' => 'modified', 'facets' => ['dependencies'] }
        ],
        'affected' => spec_records,
        'tests' => spec_records,
        'flows' => [{ 'entry_point' => 'UsersController#show', 'endpoint' => 'to', 'generation' => 1,
                      'route' => { 'verb' => 'GET', 'path' => '/users/:id' },
                      'changed_steps' => [{ 'identifier' => 'User', 'type' => 'model' }] }],
        'risks' => [],
        'coverage' => { 'complete' => false, 'affected' => 'bounded', 'tests' => 'partial', 'flows' => 'complete' },
        'unknowns' => []
      }
    end

    before do
      allow(WoodsMap::ImpactRange).to receive(:new)
        .and_return(instance_double(WoodsMap::ImpactRange, state: :available, data: report_data))
    end

    it 'reconciles 9 overlapping affected/tests on Overview and links flows' do
      get '/woods/impact', params: { from: 'gen:1', to: 'now' }
      expect(response).to have_http_status(:ok)
      expect(doc.text).to include('11 distinct typed units across changed, affected and tests',
                                  '9 tests also listed in affected',
                                  '1 code, 1 dependency-only (not code changes)')
      flows_sec = doc.at_css('section[aria-labelledby="range-flows"]')
      expect(flows_sec.css('a').map(&:text)).to include('UsersController#show')
    end

    it 'labels dependency-only changes separately from code changes on Changed' do
      get '/woods/impact', params: { from: 'gen:1', to: 'now', lens: 'changed' }
      expect(response).to have_http_status(:ok)
      expect(doc.at_css('#chg').text).to include('1 code, 1 dependency-only')
      expect(doc.at_css('table[aria-label="Changed units"]').text).to include('dependency only')
    end
  end

  describe 'typed variant links and test source_type in pre-change request rendering' do
    let(:graph) do
      {
        'nodes' => {
          'Order' => { 'type' => 'model' },
          'reports' => { 'type' => 'database_view' },
          'FactoryConsumer' => { 'type' => 'service' },
          'DbConsumer' => { 'type' => 'service' },
          'LegacyDbConsumer' => { 'type' => 'service' },
          'SharedSpec' => { 'type' => 'service' }
        },
        'reverse_via' => {
          'Order' => [
            { 'source' => 'reports', 'source_type' => 'database_view', 'type' => 'model', 'via' => 'code_reference' },
            { 'source' => 'reports', 'source_type' => 'factory', 'type' => 'model', 'via' => 'belongs_to' },
            { 'source' => 'SharedSpec', 'source_type' => 'test_mapping', 'type' => 'model', 'via' => 'test_coverage' }
          ],
          'reports' => [
            { 'source' => 'FactoryConsumer', 'source_type' => 'service', 'type' => 'factory',
              'via' => 'code_reference' },
            { 'source' => 'DbConsumer', 'source_type' => 'service', 'type' => 'database_view',
              'via' => 'code_reference' },
            { 'source' => 'LegacyDbConsumer', 'source_type' => 'service', 'via' => 'code_reference' }
          ]
        },
        'pagerank' => {}
      }
    end
    let(:typed_nodes) do
      {
        %w[Order model] => { 'type' => 'model' },
        %w[reports database_view] => { 'type' => 'database_view' },
        %w[reports factory] => { 'type' => 'factory' },
        %w[FactoryConsumer service] => { 'type' => 'service' },
        %w[DbConsumer service] => { 'type' => 'service' },
        %w[LegacyDbConsumer service] => { 'type' => 'service' },
        %w[SharedSpec service] => { 'type' => 'service' },
        %w[SharedSpec test_mapping] => { 'type' => 'test_mapping' }
      }
    end
    let(:repository) do
      repo = instance_double(
        WoodsMap::Repository,
        graph: graph,
        graph_analysis: {},
        generation_number: 1,
        generation_key: ['synthetic-variant-links', 1],
        generation_facts: { 'generation' => 1 },
        build_comparison: Woods::BuildIdentity.compare({}),
        status: { 'total_units' => typed_nodes.size, 'generation' => 1 },
        manifest: { 'total_units' => typed_nodes.size },
        freshness: { 'state' => 'current' },
        flow_failures: [],
        flows_state: :absent,
        flow_entry_points: nil,
        units_with: nil,
        generations: [1],
        retention: WoodsMap::Retention.new(:available, [])
      )
      allow(repo).to receive_messages(unit: nil, identifier_index: {})
      allow(repo).to receive(:graph_node) do |id, type: nil|
        type ? typed_nodes[[id.to_s, type.to_s]] : graph['nodes'][id.to_s]
      end
      repo
    end

    before { allow(WoodsMap::Repository).to receive(:open).and_yield(repository) }

    def affected_row(name)
      doc.css('table[aria-label="Affected units"] tbody tr:not(.sub)').find do |tr|
        tr.text.include?(name) && (name.start_with?('Legacy') || tr.text.exclude?('Legacy'))
      end
    end

    it 'links variant from and why-affected path endpoints with exact types and preserves legacy primary controls' do
      get '/woods/impact', params: { focus: 'Order', depth: 2 }
      expect(response).to have_http_status(:ok)
      from_hrefs = %w[FactoryConsumer DbConsumer LegacyDbConsumer].map do |name|
        affected_row(name).css('td')[5].at_css('a')['href']
      end
      expect(from_hrefs).to eq(['/woods/units/factory/reports',
                                '/woods/units/database_view/reports',
                                '/woods/units/database_view/reports'])
      detail_hrefs = affected_row('FactoryConsumer').next_element.css('a').pluck('href')
      expect(detail_hrefs).to include('/woods/units/factory/reports')
        .and not_include('/woods/units/database_view/reports')
    end

    it 'links test specs using exact source_type even when primary node has another type' do
      get '/woods/impact', params: { focus: 'Order', depth: 1, lens: 'tests' }
      expect(response).to have_http_status(:ok)

      tests_table = doc.at_css('table[aria-label="Mapped tests"]')
      expect(tests_table.css('a').pluck('href')).to include('/woods/units/test_mapping/SharedSpec')
      expect(tests_table.css('a').pluck('href')).not_to include('/woods/units/service/SharedSpec')
      expect(doc.at_css('nav.rail').text).to include('1 already in affected, 3 distinct')
    end
  end
end
