# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::DownstreamTriggers do
  let(:graph) do
    {
      'nodes' => {
        'CheckoutService' => { 'type' => 'service' },
        'ReceiptNotifier' => { 'type' => 'service' },
        'SendReceiptJob' => { 'type' => 'job' },
        'OrderMailer' => { 'type' => 'mailer' }
      },
      'edges' => {
        'CheckoutService' => [{ 'target' => 'ReceiptNotifier', 'type' => 'service', 'via' => 'code_reference' }],
        'ReceiptNotifier' => [{ 'target' => 'SendReceiptJob', 'type' => 'job', 'via' => 'job_enqueue' }],
        'SendReceiptJob' => [{ 'target' => 'OrderMailer', 'type' => 'mailer', 'via' => 'code_reference' },
                             { 'target' => 'ApplicationJob', 'type' => 'job', 'via' => 'inheritance' }]
      }
    }
  end
  let(:repository) { instance_double(WoodsMap::Repository, graph: graph, graph_node: nil) }
  let(:unit) { { 'identifier' => 'CheckoutService', 'type' => 'service', 'metadata' => {} } }

  it 'discovers reachable jobs and mailers across 1 to 3 hops in call order' do
    triggers = described_class.for(repository, unit)

    expect(triggers).to be_any
    expect(triggers.triggers.map { |t| [t.identifier, t.kind, t.hop, t.via_path] }).to eq(
      [
        ['SendReceiptJob', :job, 2, ['ReceiptNotifier']],
        ['OrderMailer', :mailer, 3, %w[ReceiptNotifier SendReceiptJob]]
      ]
    )
  end

  it 'isolates typed collisions so a service does not inherit a same-named model edge' do
    collision_graph = {
      'nodes' => { 'Invoice' => { 'type' => 'model' }, 'SyncInvoiceJob' => { 'type' => 'job' } },
      'edges' => { 'Invoice' => [{ 'target' => 'SyncInvoiceJob', 'type' => 'job', 'via' => 'job_enqueue' }] }
    }
    repo = instance_double(WoodsMap::Repository, graph: collision_graph)
    allow(repo).to receive(:graph_node).with('Invoice', type: 'service').and_return('type' => 'service', 'edges' => [])

    expect(described_class.for(repo, { 'identifier' => 'Invoice', 'type' => 'service', 'metadata' => {} }).triggers)
      .to be_empty
  end
end
