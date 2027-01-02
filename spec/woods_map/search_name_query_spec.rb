# frozen_string_literal: true

RSpec.describe WoodsMap::SearchNameQuery do
  let(:graph) { { 'nodes' => {}, 'reverse_via' => {} } }
  let(:repo) { instance_double(WoodsMap::Repository, graph: graph) }

  def response(rows)
    { 'results' => rows, 'total_matches' => rows.size,
      'completeness' => { 'status' => 'complete', 'reason' => 'exhausted', 'total_matches' => rows.size } }
  end

  it 'uses one complete reader pass for filtered name hits and unfiltered counts' do
    WoodsMap::Repository.open(FIXTURE_INDEX) do |repository|
      allow(repository).to receive(:search).and_call_original
      result, all = described_class.new(repository, 'User', types: ['model']).call
      expect(result['results'].pluck('type').uniq).to eq(['model'])
      expect(result['total_matches']).to eq(result['results'].size)
      expect(all.pluck('type')).to include('controller', 'database_table')
      expect(repository).to have_received(:search).once
    end
  end

  it 'uses a typed token fallback despite a literal match in another type' do
    graph['nodes']['UsersController'] = { 'type' => 'controller', 'file_path' => 'app/controllers/users_controller.rb' }
    template = { 'identifier' => 'users controller.html.erb', 'type' => 'view_template' }
    allow(repo).to receive(:search).and_return(response([template]))
    result, all = described_class.new(repo, 'users controller', types: ['controller']).call
    expect(result['results'].pluck('identifier')).to eq(['UsersController'])
    expect(all).to eq([template])
    expect(repo).to have_received(:search).once
  end

  it 'retains reader order for multiword routes even when the higher ranked name is longer' do
    names = ['GET /users/export', 'GET /users/show']
    rows = names.map { |name| { 'identifier' => name, 'type' => 'route' } }
    allow(repo).to receive(:search).and_return(response(rows))
    result, = described_class.new(repo, 'GET /users', types: ['route']).call
    expect(result['results'].pluck('identifier')).to eq(names)
    expect(repo).to have_received(:search).once
  end

  it 'paginates every token match even beyond the reader limit' do
    stub_const('WoodsMap::SearchNameQuery::FETCH_LIMIT', 1)
    stub_const('WoodsMap::SearchResults::LIMIT', 1)
    graph['nodes'] = %w[UsersController UsersControllerTest].index_with { { 'type' => 'controller' } }
    allow(repo).to receive(:search).and_return(response([]))
    page = WoodsMap::SearchResults.new(repo, 'users controller', page: 2)
    expect(page.hits.map(&:identifier)).to eq(['UsersControllerTest'])
    expect(page).to have_attributes(total_hits: 2, type_counts: { 'controller' => 2 })
    expect(page).to be_complete
    expect(repo).to have_received(:search).once
  end

  it 'still requests typed results when the broad scan stopped early' do
    partial = { 'results' => [], 'completeness' => { 'status' => 'partial', 'reason' => 'scan_budget' } }
    allow(repo).to receive(:search).and_return(partial)
    allow(repo).to receive(:search).with('User', hash_including(types: ['model']))
                                   .and_return(response([{ 'identifier' => 'User', 'type' => 'model' }]))
    result, = described_class.new(repo, 'User', types: ['model']).call
    expect(result['results'].pluck('identifier')).to eq(['User'])
  end
end
