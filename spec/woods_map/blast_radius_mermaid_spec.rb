# frozen_string_literal: true

RSpec.describe WoodsMap::BlastRadius, '#mermaid' do
  def export(reverse, filters: {}, nodes: {})
    graph = { 'nodes' => { 'Focus' => { 'type' => 'model' } }.merge(nodes), 'reverse_via' => reverse }
    repo = instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {})
    described_class.new(repo, focus: 'Focus', depth: 3, filters: filters).mermaid
  end

  def edge(id, type = 'model')
    { 'source' => id, 'source_type' => type, 'via' => 'uses' }
  end

  it 'keeps the full path through filtered intermediates and excludes unrelated hidden units' do
    reverse = { 'Focus' => [edge('Page', 'view_template'), edge('Other', 'view_template')],
                'Page' => [edge('Worker').merge('type' => 'view_template')] }
    text = export(reverse, filters: { show: 'no_views' })
    expect(text).to include('Page["Page"]', 'Focus -- uses --> Page', 'Page -- uses --> Worker')
    expect(text).not_to include('Other')
  end

  it 'assigns unique IDs to different types and names with the same sanitized spelling' do
    reverse = { 'Focus' => [edge('reports'), edge('reports', 'factory'), edge('Admin::User'), edge('Admin__User'),
                            edge('wm_1'), edge('end')] }
    text = export(reverse)
    ids = text.scan(/^  (\w+)\["/).flatten
    expect(ids.uniq.size).to eq(7)
    expect(ids).not_to include('end')
    expect(text).to include('reports (model)', 'reports (factory)', 'Admin__User["Admin__User"]')
    expect(text.scan(/--> (\w+)/).flatten).to match_array(ids - ['Focus'])
  end

  it 'marks the assumed primary type only on the legacy step, even with a typed sibling' do
    nodes = { 'X' => { 'type' => 'model' } }
    reverse = { 'Focus' => [edge('X', 'factory'), edge('X')] }
    explicit = export(reverse, nodes: nodes)
    expect(explicit).to include('X (factory)', 'X (model)')
    expect(explicit).not_to include('possible')
    reverse['Focus'].last.delete('source_type')
    legacy = export(reverse, nodes: nodes)
    model = legacy[/^(?:  )(\w+)\["X \(model\)"/, 1]
    expect(legacy).to include("Focus -- possible uses --> #{model}")
    expect(legacy.scan('possible').size).to eq(1)
  end

  it 'qualifies an untyped target even if the second variant is filtered out' do
    nodes = { 'X' => { 'type' => 'model' } }
    reverse = { 'Focus' => [edge('X'), edge('X', 'factory')], 'X' => [edge('Y')] }
    text = export(reverse, nodes: nodes, filters: { types: 'model' })
    expect(text).to include('X -- possible uses --> Y')
  end

  it 'declares a shared prefix once and keeps quote characters inside the label' do
    reverse = { 'Focus' => [edge('Page')], 'Page' => [edge('A"B').merge('type' => 'model'),
                                                      edge('Other').merge('type' => 'model')] }
    text = export(reverse)
    expect(text.scan('Focus -- uses --> Page').size).to eq(1)
    expect(text).to include('["A#quot;B"]')
  end
end
