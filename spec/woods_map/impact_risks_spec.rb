# frozen_string_literal: true

RSpec.describe WoodsMap::ImpactRisks do
  def risk(kind, id, family, extra = {})
    { 'kind' => kind, 'unit' => { 'identifier' => id, 'type' => 'model' }, 'endpoint' => 'to',
      'generation' => 2, 'evidence' => { 'family' => family, 'artifact' => 'graph_analysis.json' }.merge(extra) }
  end

  let(:risks) do
    [risk('cycle', 'Order', 'cycles', 'cycle' => %w[Order User]),
     risk('cycle', 'Order', 'cycles', 'cycle' => %w[Order Invoice]),
     risk('hub', 'User', 'hubs'),
     risk('callback', 'Invoice', 'callbacks'),
     risk('cycle', 'User', 'cycles', 'cycle' => %w[User Order])]
  end

  it 'groups high-signal kinds ahead of cycles and hubs and reports raw totals' do
    view = described_class.new(risks)

    expect(view.total).to eq(5)
    expect(view.counts_by_kind).to eq('callback' => 1, 'cycle' => 3, 'hub' => 1)
  end

  it 'folds repeated cycle records to one row per unit while keeping all evidence' do
    rows = described_class.new(risks).rows

    expect(rows.map { |r| [r.kind, r.unit['identifier'], r.count] })
      .to eq([['callback', 'Invoice', 1], ['cycle', 'Order', 2], ['cycle', 'User', 1], ['hub', 'User', 1]])
    expect(rows[1].evidences.size).to eq(2)
    expect(rows[1].summary).to include('2 cycles')
  end

  describe '#triage, the overview queue' do
    let(:queue_risks) do
      [risk('hub', 'Author', 'hubs', 'fact' => { 'dependent_count' => 2 }),
       risk('hub', 'PrintRun', 'hubs', 'fact' => { 'dependent_count' => 9 }),
       risk('bridge', 'DispatchPressJob', 'bridges', 'fact' => { 'score' => 0.72 }),
       risk('cycle', 'PressBatch', 'cycles', 'fact' => %w[PrintRun PressBatch PrintRun]),
       { 'kind' => 'callback_side_effect_change', 'unit' => { 'identifier' => 'PrintRun', 'type' => 'model' },
         'endpoint' => 'to', 'generation' => 2,
         'evidence' => { 'before' => [{ 'filter' => 'enqueue', 'type' => 'after_commit' }],
                         'after' => [{ 'filter' => 'lock_unit_cost', 'type' => 'before_save',
                                       'side_effects' => { 'columns_written' => ['unit_cost_cents'] } },
                                     { 'filter' => 'enqueue', 'type' => 'after_commit' }] } }]
    end

    it 'ranks behaviour and structure changes first and folds every hub into one last row' do
      queue = described_class.new(queue_risks).triage

      expect(queue.map(&:kind)).to eq(%w[callback_side_effect_change cycle bridge hub])
      expect([queue.last.unit['identifier'], queue.last.count]).to eq(['PrintRun', 2])
    end

    it 'gives each row a plain reason read from its record, never the artifact name' do
      reasons = described_class.new(queue_risks).triage.map { |row| WoodsMap::CopyHelper.risk_reason(row) }

      expect(reasons).to eq(
        ['Callback side effects changed: before_save lock_unit_cost writes unit_cost_cents.',
         'Part of a dependency cycle: PrintRun → PressBatch → PrintRun.',
         'DispatchPressJob joins two parts of the dependency graph. A change here can reach both parts.',
         '2 widely used units are in this comparison. PrintRun has the widest reach: 9 units use PrintRun.']
      )
      expect(reasons.join).not_to include('graph_analysis', 'hubs,')
    end

    it 'keeps a single hub as its own row and says so when a record has no detail' do
      row = described_class.new([risk('hub', 'User', 'hubs')]).triage.first

      expect(WoodsMap::CopyHelper.risk_reason(row)).to eq('Many units use User. A change here reaches all of them.')
    end
  end
end
