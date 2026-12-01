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

  it 'groups high-signal kinds ahead of cycles and reports raw totals' do
    view = described_class.new(risks)

    expect(view.total).to eq(5)
    expect(view.counts_by_kind).to eq('hub' => 1, 'callback' => 1, 'cycle' => 3)
  end

  it 'folds repeated cycle records to one row per unit while keeping all evidence' do
    rows = described_class.new(risks).rows

    expect(rows.map { |r| [r.kind, r.unit['identifier'], r.count] })
      .to eq([['hub', 'User', 1], ['callback', 'Invoice', 1], ['cycle', 'Order', 2], ['cycle', 'User', 1]])
    expect(rows[2].evidences.size).to eq(2)
    expect(rows[2].summary).to include('2 cycles')
  end
end
