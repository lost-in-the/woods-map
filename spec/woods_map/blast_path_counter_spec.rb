# frozen_string_literal: true

RSpec.describe WoodsMap::BlastPathCounter do
  def graph_for(edges)
    nodes = edges.keys.index_with { { 'type' => 'model' } }
    reverse = edges.transform_values { |ids| ids.map { |id| { 'source' => id } } }
    { 'nodes' => nodes, 'reverse_via' => reverse }
  end

  def counts(graph, depth: 3, focus: ['F'])
    described_class.new(graph, focus: focus, depth: depth).counts
  end

  it 'removes only the returning branch of a cycle regardless of order or duplicate mechanisms' do
    [%w[A B A], %w[B A]].each do |first|
      graph = graph_for('F' => first, 'A' => %w[C A], 'B' => ['C'], 'C' => %w[A F])
      expect(counts(graph)).to eq(%w[A model] => 2, %w[B model] => 1, %w[C model] => 2)
    end
  end

  it 'marks only counts that depend on an ambiguous target, including downstream units' do
    graph = graph_for('F' => %w[A B], 'A' => ['C'], 'B' => [], 'C' => ['D'], 'D' => [])
    graph['reverse_via']['F'].first['source_type'] = 'model'
    graph['reverse_via']['F'] << { 'source' => 'A', 'source_type' => 'factory' }
    expect(counts(graph)).to include(%w[C model] => nil, %w[D model] => nil, %w[B model] => 1)
    graph['reverse_via']['A'].first['type'] = 'factory'
    expect(counts(graph)).to include(%w[C model] => 1, %w[D model] => 1)
  end

  it 'keeps an explicit path when a duplicate has an ambiguous source' do
    graph = graph_for('F' => ['A'], 'A' => [])
    graph['type_index'] = { 'factory' => ['A'] }
    expect(counts(graph)[%w[A model]]).to be_nil
    graph['reverse_via']['F'] << { 'source' => 'A', 'source_type' => 'model' }
    expect(counts(graph)[%w[A model]]).to eq(1)
  end

  it 'matches enumeration of simple paths for multiple focus units at every depth' do
    random = Random.new(209)
    focus = %w[F G]
    30.times do
      edges = %w[F G A B C D E].index_with { %w[F G A B C D E].sample(random.rand(8), random: random) }
      paths = focus.map { |id| [id] }
      totals = Hash.new(0)
      (1..3).each do |depth|
        paths = paths.flat_map { |path| (edges[path.last] - focus - path).map { |id| path + [id] } }
        paths.each { |path| totals[[path.last, 'model']] += 1 }
        expect(counts(graph_for(edges), depth: depth, focus: focus)).to eq(totals)
      end
    end
  end
end
