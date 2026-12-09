# frozen_string_literal: true

RSpec.describe 'Impact relationship changes', type: :request do
  let(:delta) do
    { 'coverage' => 'complete', 'removed_count' => 1, 'added_count' => 1,
      'removed' => [{ 'target' => '<OldJob>', 'type' => 'job', 'via' => 'enqueue' }],
      'added' => [{ 'target' => 'NewJob', 'type' => 'job', 'via' => 'enqueue' }] }
  end

  def visit_range(change, focus: true)
    data = { 'schema_version' => 1,
             'range' => { 'from' => { 'generation' => 4 }, 'to' => { 'generation' => 5 } },
             'parameters' => {}, 'coverage' => {}, 'affected' => [], 'flows' => [], 'unknowns' => [],
             'changed' => [{ 'identifier' => 'Post', 'type' => 'model', 'status' => 'modified',
                             'facets' => ['dependencies'] }.merge(change)] }
    report = instance_double(WoodsMap::ImpactRange, state: :available, data: data)
    allow(WoodsMap::ImpactRange).to receive(:new).and_return(report)
    query = { from: 'gen:4', to: 'gen:5', lens: 'changed' }
    query.merge!(focus: 'Post', focus_type: 'model') if focus
    get '/woods/impact', params: query
  end

  it 'shows both sides and never links removed evidence to the current source' do
    visit_range({ 'relationship_changes' => delta })
    panel = html_response_document.at_css('[aria-labelledby="relationship-changes"]')
    expect(panel.text).to include('Relationships changed', 'Removed', '<OldJob>', 'Added', 'NewJob', 'gen 4', 'gen 5')
    expect(panel.css('a').map(&:text)).not_to include('<OldJob>')
    expect(panel.to_html).to include('&lt;OldJob&gt;')
  end

  it 'lets a reader open the comparison from the Changed tab without a preselected unit' do
    visit_range({ 'relationship_changes' => delta }, focus: false)
    url = html_response_document.css('a').find { |link| link.text == 'Compare relationships' }['href']
    expect(url).to include('focus=Post', 'focus_type=model', 'lens=changed').and end_with('#relationship-changes')
  end

  it 'does not make claims from incomplete optional records' do
    visit_range({ 'relationship_changes' => { 'coverage' => 'complete', 'removed' => [] } })
    expect(response.body).to include('This report does not include relationship changes.')
  end

  it 'does not turn an older report into an empty comparison' do
    visit_range({})
    expect(response.body).to include('This report does not include relationship changes.')
  end

  it 'states when the report only includes a subset' do
    visit_range({ 'relationship_changes' => delta.merge('coverage' => 'truncated', 'removed_count' => 25) })
    expect(response.body).to include('Showing 1 of 25 removed.')
  end
end
