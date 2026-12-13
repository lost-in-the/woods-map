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

  describe 'level-synchronous path counting and typed homonyms' do
    def stub_radius(nodes:, reverse_via:, depth: 2)
      repo = instance_double(WoodsMap::Repository, graph: { 'nodes' => nodes, 'reverse_via' => reverse_via },
                                                   graph_analysis: {})
      described_class.new(repo, focus: 'Focus', depth: depth)
    end

    def cyclic_edges
      { 'Focus' => [{ 'source' => 'A', 'source_type' => 'model', 'via' => 'belongs_to' },
                    { 'source' => 'B', 'source_type' => 'model', 'via' => 'belongs_to' }],
        'A' => [{ 'source' => 'B', 'source_type' => 'model', 'via' => 'has_many' },
                { 'source' => 'C', 'source_type' => 'model', 'via' => 'belongs_to' }],
        'B' => [{ 'source' => 'A', 'source_type' => 'model', 'via' => 'belongs_to' }],
        'C' => [{ 'source' => 'A', 'source_type' => 'model', 'via' => 'has_many' }] }
    end

    def edge(source, type: 'model', via: 'belongs_to')
      { 'source' => source, 'source_type' => type, 'via' => via }
    end

    # Independent brute-force simple typed path enumerator for small test graphs.
    def enumerate_simple_paths(reverse_via:, depth:, focus: ['Focus'])
      counts = Hash.new(0)
      focus.each { |id| walk_simple_paths(reverse_via, focus.to_set, [[id, 'model']], depth, counts) }
      counts.transform_values { |c| [c, described_class::MAX_PATHS].min }
    end

    def walk_simple_paths(reverse_via, focus_set, visited, remaining, counts)
      return if remaining.zero?

      Array(reverse_via[visited.last[0]]).map { |e| [e['source'], e['source_type'] || 'model'] }.uniq.each do |nxt|
        next if focus_set.include?(nxt[0]) || visited.include?(nxt)

        counts[nxt] += 1
        walk_simple_paths(reverse_via, focus_set, visited + [nxt], remaining - 1, counts)
      end
    end

    it 'counts paths level-synchronously without mid-frontier mutation or cyclic return inflation' do
      nodes = %w[Focus A B C].index_with { { 'type' => 'model' } }
      counts = lambda do |depth|
        rows = stub_radius(nodes: nodes, reverse_via: cyclic_edges, depth: depth).affected
        rows.to_h { |a| [a.identifier, a.path_count] }
      end
      expect(counts.call(1)).to eq('A' => 1, 'B' => 1)
      expect(counts.call(2)).to eq('A' => 2, 'B' => 2, 'C' => 1)
      expect(counts.call(3)).to eq('A' => 2, 'B' => 2, 'C' => 2)
    end

    it 'propagates unequal-length DAG arrivals while keeping shortest distance and witness' do
      nodes = %w[Focus A B C].index_with { { 'type' => 'model' } }
      edges = { 'Focus' => [edge('A'), edge('B')], 'A' => [edge('B')], 'B' => [edge('C')] }
      rows = stub_radius(nodes: nodes, reverse_via: edges, depth: 3).affected
      by_id = rows.index_by(&:identifier)

      expect(rows.to_h { |a| [a.identifier, a.path_count] }).to eq('A' => 1, 'B' => 2, 'C' => 2)
      expect([by_id['C'].distance, by_id['C'].from]).to eq([2, 'B'])
    end

    it 'counts alternate-intermediate cycles identically regardless of focus neighbour order' do
      nodes = %w[Focus A B C].index_with { { 'type' => 'model' } }
      ab_edges = { 'Focus' => [edge('A'), edge('B')], 'A' => [edge('C')], 'B' => [edge('C')], 'C' => [edge('A')] }
      ba_edges = ab_edges.merge('Focus' => [edge('B'), edge('A')])
      expected = enumerate_simple_paths(reverse_via: ab_edges, depth: 3).transform_keys(&:first)

      ab_counts = stub_radius(nodes: nodes, reverse_via: ab_edges, depth: 3).affected
                                                                            .to_h { |a| [a.identifier, a.path_count] }
      ba_counts = stub_radius(nodes: nodes, reverse_via: ba_edges, depth: 3).affected
                                                                            .to_h { |a| [a.identifier, a.path_count] }
      expect(expected).to eq('A' => 2, 'B' => 1, 'C' => 2)
      expect(ab_counts).to eq(expected)
      expect(ba_counts).to eq(expected)
    end

    it 'counts distinct typed homonym routes, dedupes parallel edges, and excludes focus reentry or self-loops' do
      nodes = { 'Focus' => { 'type' => 'model' }, 'X' => { 'type' => 'database_view' }, 'Y' => { 'type' => 'model' } }
      edges = {
        'Focus' => [edge('X', type: 'database_view'), edge('X', type: 'factory', via: 'a'),
                    edge('X', type: 'factory', via: 'b')],
        'X' => [edge('Y'), edge('Focus'), edge('X', type: 'factory')]
      }
      rows = stub_radius(nodes: nodes, reverse_via: edges, depth: 3).affected
                                                                    .to_h { |a| [[a.identifier, a.type], a.path_count] }

      expect(rows).to eq(%w[X database_view] => 1, %w[X factory] => 2, %w[Y model] => 3)
    end

    it 'combines direct and longer paths and caps path_count at MAX_PATHS' do
      mids = (1..100).map { |i| "Mid#{i}" }
      nodes = (%w[Focus Target] + mids).index_with { { 'type' => 'model' } }
      edges = { 'Focus' => [edge('Target')] + mids.map { |m| edge(m) } }
      mids.each { |m| edges[m] = [edge('Target')] }
      depth1 = stub_radius(nodes: nodes, reverse_via: edges, depth: 1).affected.find { |a| a.identifier == 'Target' }
      depth2 = stub_radius(nodes: nodes, reverse_via: edges, depth: 2).affected.find { |a| a.identifier == 'Target' }

      expect([depth1.distance, depth1.path_count]).to eq([1, 1])
      expect([depth2.distance, depth2.path_count]).to eq([1, described_class::MAX_PATHS])
    end

    it 'keeps typed homonyms distinct in affected and avoids Mermaid node_id collisions (X35)' do
      nodes = { 'Focus' => { 'type' => 'model' }, 'Admin::User' => { 'type' => 'model' },
                'Admin__User' => { 'type' => 'service' }, 'reports' => { 'type' => 'database_view' } }
      edges = { 'Focus' => [{ 'source' => 'reports', 'source_type' => 'database_view', 'via' => 'code_reference' },
                            { 'source' => 'reports', 'source_type' => 'factory', 'via' => 'code_reference' },
                            { 'source' => 'Admin::User', 'source_type' => 'model', 'via' => 'belongs_to' },
                            { 'source' => 'Admin__User', 'source_type' => 'service', 'via' => 'code_reference' }] }
      radius = stub_radius(nodes: nodes, reverse_via: edges, depth: 1)

      expect(radius.affected.select { |a| a.identifier == 'reports' }.map(&:type))
        .to contain_exactly('database_view', 'factory')
      admin_ids = radius.mermaid.lines.select { |l| l.include?('["Admin') }.map { |l| l.strip.split('[').first }
      expect(admin_ids.uniq.size).to eq(2)
    end
  end
end
