# frozen_string_literal: true

require 'spec_helper'

# Synthetic contract regressions for Impact evidence accuracy: typed identities,
# mixed-mechanism paths with explicit unknown mechanisms, population overlap
# reconciliation, dependency-only change classification, and hub-mediated evidence.
RSpec.describe WoodsMap::ImpactMediation do # rubocop:disable RSpec/SpecFilePathFormat
  describe 'BlastRadius typed identities and mixed-mechanism paths' do
    let(:graph) do
      {
        'nodes' => {
          'Order' => { 'type' => 'model' },
          'reports' => { 'type' => 'database_view' },
          'OrdersController' => { 'type' => 'controller' },
          'OrderMailer' => { 'type' => 'mailer' }
        },
        'reverse_via' => {
          'Order' => [
            { 'source' => 'reports', 'source_type' => 'database_view', 'via' => 'code_reference' },
            { 'source' => 'reports', 'source_type' => 'factory', 'via' => 'belongs_to' },
            { 'source' => 'OrdersController', 'source_type' => 'controller', 'via' => 'belongs_to' },
            { 'source' => 'OrdersController', 'source_type' => 'controller', 'via' => 'code_reference' }
          ],
          'OrdersController' => [
            { 'source' => 'OrderMailer', 'source_type' => 'mailer', 'via' => nil }
          ]
        },
        'pagerank' => {}
      }
    end
    let(:repository) { instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {}) }

    it 'retains distinct typed units that share an identifier' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 1)
      reports = radius.affected.select { |a| a.identifier == 'reports' }

      expect(reports.map(&:type)).to contain_exactly('database_view', 'factory')
    end

    it 'retains all mechanisms on multi-mechanism edges and matches via filters against any retained mechanism' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 2)
      ctrl = radius.affected.find { |a| a.identifier == 'OrdersController' }

      expect(ctrl.vias).to eq(%w[belongs_to code_reference])
      expect(radius.via_counts).to include('belongs_to' => 2, 'code_reference' => 2)

      filtered = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 1, filters: { via: ['code_reference'] })
      expect(filtered.affected.map(&:identifier)).to include('OrdersController')
    end

    it 'retains unknown mechanisms explicitly along mixed-mechanism multi-hop paths' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 2)
      mailer = radius.affected.find { |a| a.identifier == 'OrderMailer' }

      expect(mailer.via).to eq('unknown')
      expect(mailer.vias).to eq(['unknown'])
      expect(mailer.path_mechanisms).to eq(%w[belongs_to code_reference unknown])
    end
  end

  describe 'range report mixed-mechanism helper retention' do
    let(:helper) do
      Class.new do
        include ActionView::Helpers::TagHelper
        include ActionView::Helpers::OutputSafetyHelper
        include WoodsMap::ComponentsHelper
        include WoodsMap::ImpactHelper

        def unit_link(identifier, _type = nil)
          identifier.to_s
        end
      end.new
    end

    let(:mixed_path_record) do
      {
        'paths' => [
          {
            'root' => { 'identifier' => 'Order', 'type' => 'model' },
            'edges' => [
              { 'source' => { 'identifier' => 'OrdersController', 'type' => 'controller' },
                'target' => { 'identifier' => 'Order', 'type' => 'model' }, 'via' => 'code_reference' },
              { 'source' => { 'identifier' => 'OrderMailer', 'type' => 'mailer' },
                'target' => { 'identifier' => 'OrdersController', 'type' => 'controller' }, 'via' => nil }
            ]
          }
        ]
      }
    end

    it 'retains every mechanism and explicit unknown in record_mechanisms and impact_path' do
      expect(helper.record_mechanisms(mixed_path_record)).to eq('code_reference, unknown')
      expect(helper.impact_path(mixed_path_record['paths'].first)).to include('code_reference', 'unknown')
    end
  end

  describe 'ImpactMediation.population typed overlap reconciliation (9 overlap != 18 distinct)' do
    let(:spec_names) { (1..9).map { |i| "spec/models/order_#{i}_spec.rb" } }
    let(:graph) do
      nodes = { 'Order' => { 'type' => 'model' }, 'OrdersController' => { 'type' => 'controller' } }
      spec_names.each { |name| nodes[name] = { 'type' => 'test_mapping' } }
      spec_edges = spec_names.map do |name|
        { 'source' => name, 'source_type' => 'test_mapping', 'via' => 'test_coverage' }
      end
      reverse_edges = [{ 'source' => 'OrdersController', 'source_type' => 'controller', 'via' => 'code_reference' }] +
                      spec_edges
      { 'nodes' => nodes, 'reverse_via' => { 'Order' => reverse_edges }, 'pagerank' => {} }
    end
    let(:repository) do
      instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {}, unit: nil, generation_number: 1,
                                            generation_key: ['synthetic-overlap'], units_with: nil)
    end

    it 'counts 9 overlapping affected/tests as 9 overlapping and 10 distinct total, never 19' do
      review = WoodsMap::ImpactReview.new(repository, WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 1))
      expect(review.population).to include(
        counted_total: 10, mapped_tests: 9, overlapping_tests: 9, additional_tests: 0,
        distinct_total: 10, code: 1, schema: 0, test_units: 9, coverage_gaps: 1
      )
    end

    it 'treats mapped tests as additional when show=no_tests hides test units from counted' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 1, filters: { show: 'no_tests' })
      review = WoodsMap::ImpactReview.new(repository, radius)
      pop = review.population

      expect(pop).to include(
        counted_total: 1,
        mapped_tests: 9,
        overlapping_tests: 0,
        additional_tests: 9,
        distinct_total: 10
      )
    end
  end

  describe 'RangeReport population overlap and dependency-only classification' do
    let(:repository) do
      repo = instance_double(WoodsMap::Repository, generation_number: 2)
      allow(repo).to receive(:graph_node).and_return({ 'type' => 'model' })
      repo
    end
    let(:spec_records) do
      (1..9).map do |i|
        { 'identifier' => "spec/models/order_#{i}_spec.rb", 'type' => 'test_mapping',
          'distance' => 1, 'endpoint' => 'to', 'generation' => 2 }
      end
    end
    let(:report_data) do
      {
        'schema_version' => 1,
        'range' => { 'from' => { 'generation' => 1 }, 'to' => { 'generation' => 2 } },
        'parameters' => { 'depth' => 2 },
        'changed' => [
          { 'identifier' => 'Order', 'type' => 'model', 'status' => 'modified', 'facets' => ['source'],
            'source_changes' => { 'hunks' => [], 'added_lines' => 3, 'removed_lines' => 1 } },
          { 'identifier' => 'Invoice', 'type' => 'model', 'status' => 'modified', 'facets' => ['dependencies'] }
        ],
        'affected' => [
          { 'identifier' => 'Invoice', 'type' => 'model', 'distance' => 1, 'endpoint' => 'to', 'generation' => 2 }
        ] + spec_records,
        'tests' => spec_records,
        'flows' => [],
        'risks' => [],
        'coverage' => { 'complete' => false, 'affected' => 'bounded', 'tests' => 'partial', 'flows' => 'not_computed' },
        'unknowns' => [{ 'kind' => 'flow_index_unavailable' }]
      }
    end

    it 'separates dependency-only changes from code changes' do
      report = WoodsMap::RangeReport.new(report_data, repository: repository)
      order, invoice = report.changed

      expect(report.dependency_only?(order)).to be(false)
      expect(report.code_change?(order)).to be(true)
      expect(report.dependency_only?(invoice)).to be(true)
      expect(report.code_change?(invoice)).to be(false)
    end

    it 'reconciles overlapping changed, affected, and tests without double-counting (9 overlap != 18 distinct)' do
      report = WoodsMap::RangeReport.new(report_data, repository: repository)
      expect(report.population).to include(
        changed_total: 2, code_changes: 1, dependency_only_changes: 1, affected_total: 10, tests_total: 9,
        changed_affected_overlap: 1, affected_tests_overlap: 9, distinct_total: 11, unknowns_count: 1,
        categories: { code: 1, schema: 0, test_units: 9, docs: 0 }
      )
      expect(report.population[:coverage_gaps]).to contain_exactly('affected', 'tests', 'flows')
      expect(report.count('graph')).to eq(11)
    end
  end

  describe 'BlastRadius typed frontier and reverse-edge target-type filtering' do
    let(:graph) do
      {
        'nodes' => {
          'Report' => { 'type' => 'factory' },
          'Order' => { 'type' => 'model' },
          'reports' => { 'type' => 'database_view' },
          'Caller' => { 'type' => 'controller' },
          'LegacyFactoryCaller' => { 'type' => 'service' },
          'DbCaller' => { 'type' => 'service' },
          'LegacyPrimaryCaller' => { 'type' => 'service' },
          'FactoryConsumer' => { 'type' => 'service' }
        },
        'reverse_via' => {
          'Report' => [
            { 'source' => 'Caller', 'source_type' => 'controller', 'type' => 'model', 'via' => 'code_reference' },
            { 'source' => 'LegacyFactoryCaller', 'source_type' => 'service', 'via' => 'code_reference' }
          ],
          'Order' => [
            { 'source' => 'reports', 'source_type' => 'factory', 'type' => 'model', 'via' => 'belongs_to' }
          ],
          'reports' => [
            { 'source' => 'DbCaller', 'source_type' => 'service', 'type' => 'database_view',
              'via' => 'code_reference' },
            { 'source' => 'LegacyPrimaryCaller', 'source_type' => 'service', 'via' => 'code_reference' },
            { 'source' => 'FactoryConsumer', 'source_type' => 'service', 'type' => 'factory',
              'via' => 'code_reference' }
          ]
        },
        'pagerank' => {}
      }
    end
    let(:repository) { instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {}) }

    it 'does not traverse edges targeting a different variant of the focus, while keeping missing-type fallback' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Report', depth: 1)
      expect(radius.affected.map(&:identifier)).to eq(['LegacyFactoryCaller'])
    end

    it 'does not borrow primary or other-variant edges when expanding a reached variant frontier' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 2)
      consumer = radius.affected.find { |a| a.identifier == 'FactoryConsumer' }

      expect(radius.affected.map { |a| [a.identifier, a.type] })
        .to contain_exactly(%w[reports factory], %w[FactoryConsumer service])
      expect(consumer.from_type).to eq('factory')
      expect(consumer.typed_path).to eq(
        [%w[Order model belongs_to reports factory],
         %w[reports factory code_reference FactoryConsumer service]]
      )
    end

    it 'keeps missing-type reverse edges when expanding the primary node (legacy fallback control)' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'reports', depth: 1)
      expect(radius.affected.map(&:identifier)).to contain_exactly('DbCaller', 'LegacyPrimaryCaller')
    end
  end

  describe 'typed test_coverage identity and target-type filtering' do
    let(:graph) do
      {
        'nodes' => {
          'Order' => { 'type' => 'model' },
          'reports' => { 'type' => 'database_view' },
          'SharedSpec' => { 'type' => 'service' },
          'FactorySpec' => { 'type' => 'test_mapping' },
          'LegacyViewSpec' => { 'type' => 'test_mapping' }
        },
        'reverse_via' => {
          'Order' => [
            { 'source' => 'SharedSpec', 'source_type' => 'test_mapping', 'type' => 'model', 'via' => 'test_coverage' },
            { 'source' => 'reports', 'source_type' => 'factory', 'type' => 'model', 'via' => 'belongs_to' }
          ],
          'reports' => [
            { 'source' => 'FactorySpec', 'source_type' => 'test_mapping', 'type' => 'factory',
              'via' => 'test_coverage' },
            { 'source' => 'LegacyViewSpec', 'source_type' => 'test_mapping', 'via' => 'test_coverage' }
          ]
        },
        'pagerank' => {}
      }
    end
    let(:repository) do
      instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {}, unit: nil, generation_number: 1,
                                            generation_key: ['synthetic-typed-tests'], units_with: nil)
    end

    it 'preserves source_type on TestRow and reconciles overlap when primary node has another type' do
      radius = WoodsMap::BlastRadius.new(repository, focus: 'Order', depth: 1)
      review = WoodsMap::ImpactReview.new(repository, radius)
      row = review.tests.find { |t| t.spec == 'SharedSpec' }

      expect([row.spec_type, review.tests.map(&:spec)]).to eq(['test_mapping', %w[SharedSpec FactorySpec]])
      expect(review.population).to include(mapped_tests: 2, overlapping_tests: 1, additional_tests: 1,
                                           distinct_total: 3)
    end

    it 'filters test_coverage edges by target type with legacy missing-type fallback to primary' do
      expect(described_class.typed_coverage_of(graph, 'reports', target_type: 'factory'))
        .to eq([%w[FactorySpec test_mapping]])
      expect(described_class.typed_coverage_of(graph, 'reports', target_type: 'database_view'))
        .to eq([%w[LegacyViewSpec test_mapping]])
    end
  end
end
