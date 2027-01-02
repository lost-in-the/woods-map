# frozen_string_literal: true

RSpec.describe WoodsMap::RepositoryGraph do
  let(:graph) do
    {
      'nodes' => {
        'User' => { 'type' => 'model', 'file_path' => 'app/models/user.rb' },
        'Post' => { 'type' => 'model', 'file_path' => 'app/models/post.rb' }
      },
      'variants' => [
        { 'identifier' => 'User', 'type' => 'serializer',
          'edges' => [{ 'target' => 'Post', 'via' => 'serializer_ref' }] }
      ],
      'edges' => {
        'User' => [{ 'target' => 'Post', 'via' => 'association' }]
      },
      'reverse_via' => {
        'Post' => [{ 'source' => 'User', 'via' => 'association' }]
      },
      'type_index' => { 'view_template' => ['posts/show.html.erb'] },
      'pagerank' => { 'User' => 0.42 }
    }
  end

  let(:analysis) do
    {
      'hubs' => [
        { 'identifier' => 'User', 'dependent_count' => 12 },
        { 'identifier' => 'MissingUnit', 'dependent_count' => 9 }
      ],
      'domain_clusters' => [{ 'name' => 'Accounts', 'hub' => 'User' }],
      'pagerank' => { 'User' => 0.5 },
      'unmodelled_tables' => [{ 'table' => 'schema_migrations' }, 'ar_internal_metadata']
    }
  end

  let(:repository) do
    klass = Class.new do
      include WoodsMap::RepositoryGraph

      attr_reader :graph, :graph_analysis

      def initialize(graph, analysis)
        @graph = graph
        @graph_analysis = analysis
      end

      def graph_node(identifier, type: nil)
        nodes = [@graph['nodes'][identifier]].compact +
                Array(@graph['variants']).select { |v| v['identifier'] == identifier }
        type ? nodes.find { |n| n['type'] == type.to_s } : nodes.first
      end
    end
    klass.new(graph, analysis)
  end

  it 'resolves published hubs to their primary type and drops missing units' do
    expect(repository.hubs).to eq([{ identifier: 'User', type: 'model', dependents: 12 }])
    expect(repository.hubs(limit: 1)).to eq([{ identifier: 'User', type: 'model', dependents: 12 }])
  end

  it 'applies the hub limit before dropping unavailable units' do
    analysis['hubs'].reverse!
    expect(repository.hubs(limit: 1)).to be_empty
  end

  it 'distinguishes omitted domain clusters from an empty published list' do
    analysis.delete('domain_clusters')
    expect(repository).not_to be_domain_clusters_published
    expect(repository.domain_clusters).to eq([])
    analysis['domain_clusters'] = []
    expect(repository).to be_domain_clusters_published
    expect(repository.domain_clusters).to eq([])
  end

  it 'does not substitute the primary edges for an absent variant' do
    expect(repository.edges_from('User', type: 'factory')).to be_empty
  end

  it 'resolves primary and variant outgoing edges, reverse edges, and type indexes' do
    expect(repository.edges_from('User', type: 'model')).to eq([{ 'target' => 'Post', 'via' => 'association' }])
    expect(repository.edges_from('User', type: 'serializer')).to eq([{ 'target' => 'Post', 'via' => 'serializer_ref' }])
    expect(repository.reverse_edges_to('Post')).to eq([{ 'source' => 'User', 'via' => 'association' }])
    expect(repository.type_index('view_template')).to eq(['posts/show.html.erb'])
  end

  it 'exposes domain clusters, pageranks, and normalized unmodelled tables' do
    expect(repository).to be_domain_clusters_published
    expect(repository.domain_clusters).to eq([{ 'name' => 'Accounts', 'hub' => 'User' }])
    expect([repository.graph_pagerank, repository.analysis_pagerank]).to eq([{ 'User' => 0.42 }, { 'User' => 0.5 }])
    expect(repository.unmodelled_tables).to eq(%w[schema_migrations ar_internal_metadata])
  end
end
