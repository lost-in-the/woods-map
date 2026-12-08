# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::ImpactMediation do
  let(:radius) do
    instance_double(
      WoodsMap::BlastRadius,
      focus: ['BillingService'],
      hubs: { 'Account' => 42 },
      direct: [WoodsMap::BlastRadius::Affected.new(identifier: 'Account', type: 'model', distance: 1, path: [])],
      transitive: [WoodsMap::BlastRadius::Affected.new(identifier: 'NotifyJob', type: 'job', distance: 2,
                                                       path: [%w[BillingService code_reference Account],
                                                              %w[Account job_enqueue NotifyJob]])],
      show: 'all',
      documentation: [],
      counted: [
        WoodsMap::BlastRadius::Affected.new(identifier: 'Account', type: 'model', distance: 1, path: []),
        WoodsMap::BlastRadius::Affected.new(identifier: 'NotifyJob', type: 'job', distance: 2,
                                            path: [%w[BillingService code_reference Account],
                                                   %w[Account job_enqueue NotifyJob]])
      ],
      reached: [
        WoodsMap::BlastRadius::Affected.new(identifier: 'Account', type: 'model', distance: 1, path: []),
        WoodsMap::BlastRadius::Affected.new(identifier: 'NotifyJob', type: 'job', distance: 2,
                                            path: [%w[BillingService code_reference Account],
                                                   %w[Account job_enqueue NotifyJob]])
      ]
    )
  end

  it 'identifies mediating hub models on transitive paths and reconciles totals' do
    by_id = radius.reached.index_by(&:identifier)

    expect(described_class.via_hub(radius, by_id, 'BillingService')).to be_nil
    expect(described_class.via_hub(radius, by_id, 'NotifyJob')).to eq('Account')
    expect(described_class.reconciliation(radius, 3))
      .to eq(code: 2, schema: 0, test_units: 0, counted_docs: 0, docs: 0, tests: 3,
             direct: 1, transitive: 1, total: 2)
  end

  describe 'real BlastRadius reconciliation with transitive documentation' do
    let(:doc_repo) do
      graph = {
        'nodes' => { 'Focus' => { 'type' => 'model' }, 'ServiceA' => { 'type' => 'service' },
                     'SpecA' => { 'type' => 'test_mapping' }, 'GuideDoc' => { 'type' => 'doc' } },
        'reverse_via' => {
          'Focus' => [{ 'source' => 'ServiceA', 'source_type' => 'service', 'via' => 'code_reference' },
                      { 'source' => 'SpecA', 'source_type' => 'test_mapping', 'via' => 'test_coverage' }],
          'ServiceA' => [{ 'source' => 'GuideDoc', 'source_type' => 'doc', 'via' => 'doc_reference' }]
        },
        'pagerank' => {}
      }
      instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {}, generation_number: 1)
    end

    it 'keeps direct + transitive == total and separates excluded docs in default view' do
      rec = described_class.reconciliation(WoodsMap::BlastRadius.new(doc_repo, focus: ['Focus'], depth: 2), 1)
      expect(rec).to eq(code: 1, schema: 0, test_units: 1, counted_docs: 0, docs: 1, tests: 1,
                        direct: 2, transitive: 0, total: 2)
    end

    it 'counts docs once without double-counting when show=with_docs is active' do
      radius = WoodsMap::BlastRadius.new(doc_repo, focus: ['Focus'], depth: 2, filters: { show: 'with_docs' })
      rec = described_class.reconciliation(radius, 1)
      expect(rec).to eq(code: 1, schema: 0, test_units: 1, counted_docs: 1, docs: 0, tests: 1,
                        direct: 2, transitive: 1, total: 3)
    end
  end
end
