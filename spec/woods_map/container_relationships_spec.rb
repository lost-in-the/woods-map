# frozen_string_literal: true

RSpec.describe WoodsMap::ContainerRelationships do
  let(:nodes) do
    {
      'UsersController' => { 'type' => 'controller', 'container' => 'web' },
      'NotifyJob' => { 'type' => 'job', 'container' => 'jobs' },
      'User' => { 'type' => 'model', 'container' => 'database', 'database' => 'primary' }
    }
  end

  def relationships_for(edges)
    graph = { 'nodes' => nodes, 'edges' => edges }
    repository = instance_double(WoodsMap::Repository, graph: graph)
    allow(repository).to receive(:graph_node) do |identifier, type: nil|
      node = graph.dig('nodes', identifier)
      node && (type.nil? || node['type'].to_s == type.to_s) ? node : nil
    end
    described_class.new(repository).to_a
  end

  it 'labels database edges by recorded mechanisms instead of inferred reads and writes' do
    edges = { 'UsersController' => [{ 'target' => 'User', 'via' => 'code_reference' }] }
    rel = relationships_for(edges).find { |r| r.from == 'web' && r.to == 'db_primary' }

    expect(rel).to have_attributes(label: 'references', mechanism: 'code_reference',
                                   edges: '1 code_reference', source: 'typed edges')
  end

  it 'lists up to three sorted recorded mechanisms for database edges without inventing Active Record' do
    edges = {
      'UsersController' => [
        { 'target' => 'User', 'via' => 'code_reference' },
        { 'target' => 'User', 'via' => 'association' }
      ]
    }
    rel = relationships_for(edges).find { |r| r.from == 'web' && r.to == 'db_primary' }

    expect(rel).to have_attributes(label: 'references', mechanism: 'association, code_reference',
                                   edges: '1 association, 1 code_reference', source: 'typed edges')
  end

  it 'keeps async job edges as enqueues and omits edges leaving a database' do
    edges = {
      'UsersController' => [{ 'target' => 'NotifyJob', 'via' => 'job_enqueue' }],
      'User' => [{ 'target' => 'NotifyJob', 'via' => 'job_enqueue' }]
    }
    rels = relationships_for(edges)

    expect(rels.map(&:from)).to eq(['web'])
    expect(rels.first).to have_attributes(to: 'jobs', label: 'enqueues', mechanism: 'perform_later')
  end
end
