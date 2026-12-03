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
      .to eq(code: 2, tests: 3, schema: 0, docs: 0, direct: 1, transitive: 1, total: 2)
  end
end
