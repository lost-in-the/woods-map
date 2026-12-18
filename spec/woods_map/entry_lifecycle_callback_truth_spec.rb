# frozen_string_literal: true

# Synthetic flow steps with no recorded edge to the concern implementation.
RSpec.describe WoodsMap::EntryLifecycle do
  let(:steps) do
    [WoodsMap::LifecycleBuilder::Step.new(n: 1, label: 'PostsController#create', unit: 'PostsController',
                                          type: 'controller', via: :entry, operations: []),
     WoodsMap::LifecycleBuilder::Step.new(n: 2, label: 'Taggable#normalize_tags', unit: 'Taggable',
                                          type: 'concern', via: :call, operations: [])]
  end
  let(:entry) do
    described_class.new(nil, { 'identifier' => 'PostsController', 'type' => 'controller',
                               'metadata' => { 'actions' => ['create'] } })
  end

  before { allow(entry).to receive(:steps).and_return(steps) }

  it 'does not turn an unlinked concern implementation into a browser sequence call' do
    expect(entry.sequence).to include('participant Unknown as Caller not recorded', 'Unknown->>P1:')
    expect(entry.sequence).not_to include('In->>P1:')
    expect(entry.size('sequence')).to eq(6)
  end

  it 'does not turn an unlinked concern implementation into a browser flowchart call' do
    expect(entry.flowchart).to include('unknown(["Caller not recorded"])', 'unknown --> s2')
    expect(entry.flowchart).not_to include('in --> s2')
    expect(entry.size('flowchart')).to eq(4)
  end

  it 'preserves a recorded caller without an unknown participant' do
    steps.last.caller = steps.first.label
    expect(entry.sequence).to include('P0->>P1:')
    expect(entry.sequence).not_to include('participant Unknown')
    expect(entry.flowchart).to include('s1 --> s2')
    expect(entry.size('sequence')).to eq(5)
  end
end
