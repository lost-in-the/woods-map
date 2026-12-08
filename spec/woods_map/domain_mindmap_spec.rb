# frozen_string_literal: true

RSpec.describe WoodsMap::DomainMindmap do
  let(:clusters) do
    [{ 'name' => 'Billing', 'hub' => 'Invoice', 'members' => %w[Charge Invoice Plan(old)] },
     { 'name' => 'Users', 'hub' => 'User', 'members' => (1..10).map { |i| "U#{i}" } + ['User'] }]
  end

  let(:typed_clusters) do
    routes = ('a'..'h').map { |ch| { 'identifier' => "DELETE /billing/#{ch}", 'type' => 'route' } }
    core = [{ 'identifier' => 'Billing::Charge', 'type' => 'model' },
            { 'identifier' => 'Billing::Invoice', 'type' => 'model' },
            { 'identifier' => 'Billing::InvoicesController', 'type' => 'controller' },
            { 'identifier' => 'Billing::TaxService', 'type' => 'service' }]
    [{ 'name' => 'Billing', 'hub' => 'Billing::Invoice',
       'members' => (routes + core).pluck('identifier'), 'typed_members' => routes + core }]
  end

  it 'puts the system at the root, each cluster with its hub first and a count of the rest' do
    text = described_class.new(clusters, system_name: 'Blog (main)').mermaid
    expect(text.lines.first(5).map(&:rstrip)).to eq(['mindmap', '  root((Blog main))', '    Billing', '      Invoice',
                                                     '      Charge'])
    expect(text).to include('      Plan old', '      +3 more')
  end

  it 'orders typed cluster members by type priority then weight so models and controllers precede routes' do
    weights = { 'Billing::Charge' => 0.25, 'Billing::InvoicesController' => 0.12, 'Billing::TaxService' => 0.08 }
    text = described_class.new(typed_clusters, system_name: 'Shop', weights: weights).mermaid
    members = text.lines.drop(3).map(&:strip)

    expect(members.first(4)).to eq(%w[Billing::Invoice Billing::Charge Billing::InvoicesController Billing::TaxService])
    expect(members.last).to eq('+4 more')
  end

  it 'names the budget instead of drawing too many clusters' do
    stub_const('WoodsMap::DomainMindmap::CLUSTER_BUDGET', 1)
    expect(described_class.new(clusters, system_name: 'Blog').refusal).to include('over the mindmap budget of 1')
  end
end
