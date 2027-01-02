# frozen_string_literal: true

RSpec.describe WoodsMap::BlastRadius do
  def radius(**options)
    WoodsMap::Repository.open(FIXTURE_INDEX) { |repository| described_class.new(repository, **options) }
  end

  it 'reaches the dependents of the focus breadth first, one path each, never re-entering the focus' do
    r = radius(focus: 'User', depth: 2)
    expect(r.direct.map(&:identifier)).to contain_exactly('CreateUsers', 'Micropost', 'Relationship', 'User::aasm',
                                                          'UsersController')
    expect(r.transitive.map(&:identifier)).to include('MicropostsController', 'users/show.html.erb', 'GET /users')
    expect(r.affected.map(&:identifier)).not_to include('User')
    show = r.affected.find { |a| a.identifier == 'users/show.html.erb' }
    expect(show.path).to eq([%w[User code_reference UsersController],
                             ['UsersController', 'view_render', 'users/show.html.erb']])
  end

  it 'counts paths before filtering and retains one shortest example' do
    graph = { 'nodes' => %w[F A B].index_with { { 'type' => 'model' } },
              'reverse_via' => { 'F' => [{ 'source' => 'A' }, { 'source' => 'B', 'via' => 'call' }],
                                 'A' => [{ 'source' => 'B' }] } }
    repo = instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {})
    radius = described_class.new(repo, focus: 'F', filters: { via: 'call' })
    expect(radius.affected.map(&:identifier)).to eq(['B'])
    expect(radius.affected.first.path).to eq([%w[F call B]])
    expect(radius.path_count(radius.affected.first)).to eq(2)
  end

  it 'filters by depth, type and mechanism' do
    expect(radius(focus: 'User', depth: 1).affected.map(&:distance).uniq).to eq([1])
    expect(radius(focus: 'User', filters: { types: 'controller' }).affected.map(&:type).uniq).to eq(['controller'])
    expect(radius(focus: 'User', filters: { via: ['belongs_to'] }).affected.map(&:identifier))
      .to contain_exactly('Micropost', 'Relationship')
  end

  it 'hides what the show control names but keeps it in the reached count' do
    hidden = radius(focus: 'User', filters: { show: 'no_views' })
    expect(hidden.affected.map(&:type)).not_to include('view_template')
    expect(hidden.reached.map(&:type)).to include('view_template')
  end

  it 'separates unknown focus names and splits a comma list' do
    r = radius(focus: 'User,Nope', depth: 1)
    expect(r.focus).to eq(['User'])
    expect(r.unknown).to eq(['Nope'])
    expect(radius(focus: nil)).to be_empty
  end

  it 'annotates hubs and cycles, weighs by PageRank and draws the paths' do
    r = radius(focus: 'User', depth: 1)
    expect(r.notes('User')).to eq(['key unit, 19 dependents by identifier', 'in a cycle'])
    expect(r.weight('User')).to be > r.weight('CreateUsers')
    expect(r.dependent_count('User')).to eq(6)
    expect(r.mermaid).to start_with('flowchart LR').and include('User -- belongs_to --> Micropost', 'class User focus')
  end

  it 'counts typed dependents: one source under two types is two units, the same typed source twice is one' do
    graph = { 'nodes' => { 'Widget' => { 'type' => 'model' }, 'reports' => { 'type' => 'database_view' } },
              'reverse_via' => { 'Widget' => [
                { 'source' => 'reports', 'source_type' => 'database_view', 'via' => 'code_reference' },
                { 'source' => 'reports', 'source_type' => 'factory', 'via' => 'code_reference' },
                { 'source' => 'reports', 'source_type' => 'factory', 'via' => 'belongs_to' },
                { 'source' => 'Gadget', 'via' => 'code_reference' }
              ] } }
    repository = instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {})
    expect(described_class.new(repository, focus: 'Widget').dependent_count('Widget')).to eq(3)
  end

  it 'keeps direct + transitive aligned with counted when documentation sits 2+ hops out' do
    graph = {
      'nodes' => { 'Widget' => { 'type' => 'model' }, 'WidgetsController' => { 'type' => 'controller' },
                   'docs/widgets.md' => { 'type' => 'doc' } },
      'reverse_via' => {
        'Widget' => [{ 'source' => 'WidgetsController', 'source_type' => 'controller', 'via' => 'code_reference' }],
        'WidgetsController' => [{ 'source' => 'docs/widgets.md', 'source_type' => 'doc', 'via' => 'doc_reference' }]
      }
    }
    repo = instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {})
    default_radius = described_class.new(repo, focus: 'Widget', depth: 2)
    with_docs = described_class.new(repo, focus: 'Widget', depth: 2, filters: { show: 'with_docs' })

    expect([default_radius.transitive, with_docs.transitive.map(&:identifier)]).to eq([[], ['docs/widgets.md']])
  end
end
