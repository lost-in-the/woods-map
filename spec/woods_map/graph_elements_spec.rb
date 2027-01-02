# frozen_string_literal: true

RSpec.describe WoodsMap::GraphElements do
  it 'memoizes GraphElements#node_id across repeated node and edge builds' do
    WoodsMap::Repository.open(FIXTURE_INDEX) do |repo|
      elements = described_class.new(repo, %w[User model])
      edge = WoodsMap::Neighbourhood::Edge.new(from: 'Micropost', from_type: 'model', to: 'User', to_type: 'model',
                                               via: 'belongs_to', depth: 1)
      allow(described_class).to receive(:node_id).and_call_original
      2.times do
        elements.node(%w[User model])
        elements.edge(edge)
      end
      expect(described_class).to have_received(:node_id).with(%w[User model]).once
      expect(described_class).to have_received(:node_id).with(%w[Micropost model]).once
    end
  end
end
