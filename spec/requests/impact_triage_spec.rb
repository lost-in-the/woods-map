# frozen_string_literal: true

require_relative '../support/range_report_fixture'

# The review paths of the polish rounds: a warning on a changed unit opens
# the diff of that typed unit, only when Woods compared its source on both
# sides; candidate tests come with a command to run them, the Impact chooser
# offers both modes, and the Trail chooser names each action's route.
RSpec.describe 'Impact triage and chooser actions', type: :request do
  include RangeReportFixture

  let(:doc) { html_response_document }

  # The hub warning names User the model; the changed records are what a test varies.
  def queue_diff(*changed)
    stub_range_report(range_report_data.merge('changed' => changed))
    get '/woods/impact', params: { from: 'gen:1', to: 'now' }
    doc.css('.review-queue .alert-row a.btn').find { |a| a.text == 'View diff' }&.[]('href')
  end

  def user_change(status: 'modified', type: 'model', source: true)
    { 'identifier' => 'User', 'type' => type, 'status' => status, 'facets' => ['source'] }
      .merge(source ? { 'source_changes' => { 'hunks' => [], 'added_lines' => 1, 'removed_lines' => 0 } } : {})
  end

  it 'opens the typed change at its row when Woods compared its source on both sides' do
    href = queue_diff(user_change(type: 'serializer'), user_change)
    expect(href).to include('lens=changed', 'focus=User', 'focus_type=model', '#changed-2')
  end

  it 'offers no View diff for a change without source on both sides' do
    expect([queue_diff(user_change(source: false)), queue_diff(user_change(status: 'removed')),
            queue_diff(user_change(type: 'serializer'))]).to eq([nil, nil, nil])
  end

  it 'opens only the focused type when two changed units share an identifier' do
    stub_range_report(range_report_data.merge('changed' => [user_change(type: 'serializer'), user_change]))
    get '/woods/impact', params: { from: 'gen:1', to: 'now', lens: 'changed', focus: 'User', focus_type: 'model' }
    expect(doc.css('table[aria-label="Changed units"] tr.focus').pluck('id')).to eq(['changed-2'])
  end

  it 'says how many folded hubs changed and how many the changes reach' do
    risks = [['User', 'model', 6], ['UsersController', 'controller', 15]].map do |id, type, deps|
      { 'kind' => 'hub', 'unit' => { 'identifier' => id, 'type' => type },
        'endpoint' => 'to', 'generation' => 1, 'evidence' => { 'fact' => { 'dependent_count' => deps } } }
    end
    stub_range_report(range_report_data.merge('risks' => risks))
    get '/woods/impact', params: { from: 'gen:1', to: 'now' }
    expect(doc.at_css('.review-queue .alert-row-meta').text)
      .to eq('2 key units: 1 changed, 1 affected. UsersController has the widest reach: 15 units use ' \
             'UsersController.')
  end

  it 'lists candidate tests with a command that runs their spec files' do
    tests = [{ 'identifier' => 'spec/models/user_spec.rb', 'type' => 'test_mapping', 'endpoint' => 'to',
               'generation' => 1 }]
    stub_range_report(range_report_data.merge('tests' => tests))
    get '/woods/impact', params: { from: 'gen:1', to: 'now' }
    expect(doc.at_css('.candidate-tests pre.cmd').text).to eq('bin/rspec spec/models/user_spec.rb')
  end

  it 'offers one compare card with the latest snapshot pair preselected and one primary action' do
    allow_any_instance_of(WoodsMap::Repository).to receive(:generations).and_return([1, 2, 3]) # rubocop:disable RSpec/AnyInstance
    get '/woods/impact'
    card = doc.at_css('form.snapshot-card[action="/woods/impact"]')
    picked = card.css('select').to_h { |select| [select['name'], select.at_css('option[selected]').text] }
    expect([picked, card.css('button.btn.primary').map(&:text)])
      .to eq([{ 'from' => 'Snapshot 2', 'to' => 'Snapshot 3 (latest)' }, ['Compare']])
  end

  it 'names each controller action by its route on the Trail chooser' do
    get '/woods/trail'
    row = doc.css('.pick-list li').find { |li| li.at_css('a')&.text == 'UsersController#create' }
    expect(row&.at_css('.route-ctx')&.text).to eq('POST /users')
  end
end
