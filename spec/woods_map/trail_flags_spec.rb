# frozen_string_literal: true

RSpec.describe WoodsMap::TrailFlags do
  let(:repo) do
    instance_double(
      WoodsMap::Repository,
      graph_analysis: {
        'hubs' => [
          { 'identifier' => 'SmallModel', 'dependent_count' => 2 },
          { 'identifier' => 'CoreModel', 'dependent_count' => 7 }
        ]
      },
      graph: { 'edges' => {} },
      graph_node: nil
    )
  end

  let(:small_unit) { { 'identifier' => 'SmallModel', 'type' => 'model', 'metadata' => { 'callbacks' => [] } } }
  let(:core_unit) do
    {
      'identifier' => 'CoreModel',
      'type' => 'model',
      'metadata' => {
        'callbacks' => [
          { 'type' => 'after_save', 'filter' => 'enqueue_sync',
            'side_effects' => { 'jobs_enqueued' => ['SyncJob'] } },
          { 'type' => 'after_commit', 'filter' => 'enqueue_audit',
            'side_effects' => { 'jobs_enqueued' => ['AuditJob'] } }
        ]
      }
    }
  end

  before do
    allow(repo).to receive(:unit).with('SmallModel', type: 'model').and_return(small_unit)
    allow(repo).to receive(:unit).with('CoreModel', type: 'model').and_return(core_unit)
  end

  it 'ignores hubs below the minimum dependent floor and flags real hubs honestly' do
    flags = described_class.new(repo, [], pins: [%w[SmallModel model], %w[CoreModel model]]).flags
    hubs = flags.select { |f| f.rule == described_class::RULES[:hub] }

    expect(hubs.map(&:identity)).to eq([%w[CoreModel model]])
    expect(hubs.first.text).to include('Used directly by 7 units.')
  end

  it 'warns when a non-commit model callback enqueues a job inside the DB transaction' do
    flags = described_class.new(repo, [], pins: [%w[CoreModel model]]).flags
    tx = flags.select { |f| f.rule == described_class::RULES[:tx_enqueue] }

    expect(tx.size).to eq(1)
    expect(tx.first.severity).to eq(:warn)
    expect(tx.first.text).to include('after_save enqueue_sync enqueues SyncJob inside the DB transaction')
  end

  it 'ignores params guard clauses in if-without-else flags (#201)' do
    step = WoodsMap::LifecycleBuilder::Step.new(
      n: 1, unit: 'ArticlesController', type: 'controller', method_name: 'index',
      operations: [{ type: :conditional, kind: 'if', condition: 'params[:q].present?', else_ops: [] }]
    )
    allow(repo).to receive(:unit).with('ArticlesController', type: 'controller').and_return(nil)
    flags = described_class.new(repo, [step]).flags
    expect(flags.select { |f| f.rule == described_class::RULES[:no_else] }).to be_empty
  end
end
