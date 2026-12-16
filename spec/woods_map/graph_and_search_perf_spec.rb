# frozen_string_literal: true

RSpec.describe 'Graph payload deduplication, hot-loop memoization, and in-memory Palette search (#203)',
               type: :request do
  it 'renders a single Export menu on the Graph explorer instead of duplicating Mermaid tools in the fallback' do
    get '/woods/units/model/User/graph'
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css('details.dia-export').size).to eq(1)
  end

  it 'memoizes GraphElements#node_id across repeated node and edge builds' do
    WoodsMap::Repository.open(FIXTURE_INDEX) do |repo|
      elements = WoodsMap::GraphElements.new(repo, %w[User model])
      edge = WoodsMap::Neighbourhood::Edge.new(from: 'Micropost', from_type: 'model', to: 'User', to_type: 'model',
                                               via: 'belongs_to', depth: 1)
      allow(WoodsMap::GraphElements).to receive(:node_id).and_call_original
      2.times do
        elements.node(%w[User model])
        elements.edge(edge)
      end
      expect(WoodsMap::GraphElements).to have_received(:node_id).with(%w[User model]).once
      expect(WoodsMap::GraphElements).to have_received(:node_id).with(%w[Micropost model]).once
    end
  end

  it 'serves SearchNameQuery in a single in-memory pass on Repository without calling IndexReader#search' do
    WoodsMap::Repository.open(FIXTURE_INDEX) do |repo|
      allow(repo).to receive(:search).and_call_original

      single, unfiltered = WoodsMap::SearchNameQuery.new(repo, 'User', types: ['model']).call
      expect(single['results'].first['identifier']).to eq('User')
      expect(unfiltered.map { |r| r['type'] }.uniq).to include('model', 'controller', 'database_table')

      multi, = WoodsMap::SearchNameQuery.new(repo, 'users controller').call
      expect(multi['results'].pluck('identifier')).to include('UsersController')
      expect(repo).not_to have_received(:search)
    end
  end
end
