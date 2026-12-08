# frozen_string_literal: true

RSpec.describe WoodsMap::Repository do
  it 'opens the published generation and reports its status' do
    status = described_class.open(FIXTURE_INDEX, &:status)
    expect(status['generation']).to eq(1)
    expect(status['total_units']).to eq(21)
    expect(status['git_branch']).to eq('main')
  end

  it 'reads units through the pinned generation' do
    identifiers = described_class.open(FIXTURE_INDEX) { |repo| repo.units(type: 'model').map { |u| u['identifier'] } }
    expect(identifiers).to contain_exactly('User', 'Micropost', 'Relationship')
  end

  it 'raises Unavailable for a missing index' do
    expect { described_class.open('/nonexistent/woods') { |_| nil } }.to raise_error(described_class::Unavailable)
  end

  describe '#units_with (woods#837)' do
    let(:graph) do
      { 'nodes' => { 'WidgetsController' => { 'type' => 'controller', 'unresolved_render_count' => 2 },
                     'Widget' => { 'type' => 'model' } },
        'node_facts' => %w[fact_actions unresolved_render_count] }
    end
    let(:repository) { described_class.new(synthetic_published_index) }

    before do
      allow(Woods::MCP::IndexReader).to receive(:new).and_return(instance_double(Woods::MCP::IndexReader))
      allow(repository).to receive(:graph).and_return(graph)
    end

    it "answers the generation's node summary from the shared graph, once per generation" do
      skip 'needs a Woods that summarises node facts (woods#837)' unless defined?(Woods::PublishedIndex::NodeFacts)

      rows = [{ 'identifier' => 'WidgetsController', 'type' => 'controller', 'count' => 2 }]
      2.times { expect(repository.units_with(:unresolved_renders)).to eq(rows) }
      expect(repository).to have_received(:graph).once
    end

    it 'answers nil for a generation whose writer does not summarise the fact' do
      skip 'needs a Woods that summarises node facts (woods#837)' unless defined?(Woods::PublishedIndex::NodeFacts)

      graph.delete('node_facts')
      expect(repository.units_with(:unresolved_renders)).to be_nil
    end

    it 'answers nil with a Woods that does not publish the summaries' do
      hide_const('Woods::PublishedIndex::NodeFacts')
      expect(repository.units_with(:unresolved_renders)).to be_nil
    end
  end

  describe 'typed graph lookup' do
    let(:primary) { { 'type' => 'factory', 'file_path' => 'spec/factories/reports.rb' } }
    let(:variant) do
      { 'identifier' => 'Report', 'type' => 'model', 'file_path' => 'app/models/report.rb', 'edges' => [] }
    end
    let(:graph) { { 'nodes' => { 'Report' => primary }, 'variants' => [variant] } }
    let(:reader) { instance_double(Woods::MCP::IndexReader) }
    let(:repository) do
      described_class.new(synthetic_published_index)
    end

    before do
      allow(Woods::MCP::IndexReader).to receive(:new).and_return(reader)
      allow(repository).to receive(:graph).and_return(graph)
    end

    it 'finds every type from the primary node and the published flat variants array' do
      expect(repository.identifier_types('Report')).to eq(%w[factory model])
    end

    it 'retains primary-node precedence for consumers that choose the first type' do
      primary['type'] = 'service'
      expect(repository.identifier_types('Report')).to eq(%w[service model])
    end

    it 'leaves an unknown constant unresolved when the graph contains variants' do
      expect(repository.identifier_types('Missing')).to eq([])
      expect(repository.graph_node('Missing')).to be_nil
    end

    it 'selects the matching typed node without falling back to a different type' do
      expect(repository.graph_node('Report', type: 'model')).to eq(variant)
      expect(repository.graph_node('Report', type: 'controller')).to be_nil
      expect(repository.graph_node('Report')).to eq(primary)
    end

    it 'retains compatibility with graphs that have no variants section' do
      graph.delete('variants')
      expect(repository.identifier_types('Report')).to eq(['factory'])
      expect(repository.identifier_types('Missing')).to eq([])
      expect(repository.graph_node('Report', type: 'factory')).to eq(primary)
    end

    it 'attaches the matching file path to each typed search result' do
      rows = %w[factory model].map { |type| { identifier: 'Report', type: type, match_field: 'identifier' } }
      allow(reader).to receive(:search).with('Report').and_return(results: rows, complete: true)
      results = repository.search('Report')['results']
      expect(results.pluck('file_path')).to eq(%w[spec/factories/reports.rb app/models/report.rb])
      expect(results.pluck('type')).to eq(%w[factory model])
    end
  end

  describe '#freshness' do
    let(:status_double) { instance_double(Woods::SourceInputs::Status, call: { 'state' => 'current' }) }

    around do |example|
      previous = ENV.fetch('WOODS_SOURCE_ROOT', nil)
      ENV.delete('WOODS_SOURCE_ROOT')
      WoodsMap::FreshnessCache.reset!
      example.run
    ensure
      ENV['WOODS_SOURCE_ROOT'] = previous
      WoodsMap::FreshnessCache.reset!
    end

    it 'passes relocated_root from ServedIdentity.app_root when WOODS_SOURCE_ROOT is unset' do
      skip 'needs a Woods that supports relocated_root' unless defined?(Woods::MCP::ServedIdentity)

      index = synthetic_published_index
      allow(Woods::MCP::ServedIdentity).to receive(:app_root).with(index.index_dir.to_s).and_return('/host/checkout')
      allow(Woods::SourceInputs::Status).to receive(:new).and_return(status_double)

      expect(described_class.new(index).freshness).to eq('state' => 'current')
      expect(Woods::SourceInputs::Status).to have_received(:new).with(
        output_dir: index.index_dir, payload_dir: index.payload_dir, generation: index.generation_number,
        mode: 'quick', root: nil, relocated_root: '/host/checkout'
      )
    end

    it 'passes WOODS_SOURCE_ROOT as explicit root without relocated_root when set' do
      index = synthetic_published_index
      allow(Woods::SourceInputs::Status).to receive(:new).and_return(status_double)
      ENV['WOODS_SOURCE_ROOT'] = '/explicit/checkout'

      expect(described_class.new(index).freshness).to eq('state' => 'current')
      expect(Woods::SourceInputs::Status).to have_received(:new).with(
        output_dir: index.index_dir, payload_dir: index.payload_dir, generation: index.generation_number,
        mode: 'quick', root: '/explicit/checkout'
      )
    end
  end
end
