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
        'SendReceiptJob' => [{ 'target' => 'OrderMailer', 'type' => 'mailer', 'via' => 'mailer_call' },
                             { 'target' => 'ApplicationJob', 'type' => 'job', 'via' => 'inheritance' }]
      }
    }
  end
  let(:repository) { instance_double(WoodsMap::Repository, graph: graph) }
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
end
