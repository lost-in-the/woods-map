# frozen_string_literal: true

RSpec.describe WoodsMap::RangeReport do
  let(:unit) do
    {
      'identifier' => 'User',
      'type' => 'model',
      'metadata' => {
        'methods' => [
          { 'name' => 'full_name', 'kind' => 'instance', 'line' => 5, 'end_line' => 8, 'owner' => 'User' },
          { 'name' => 'active', 'kind' => 'singleton', 'line' => 10, 'end_line' => 12, 'owner' => 'User' },
          { 'name' => 'untouched', 'kind' => 'instance', 'line' => 15, 'end_line' => 18, 'owner' => 'User' }
        ]
      }
    }
  end

  let(:repository) do
    instance_double(WoodsMap::Repository, generation_number: 2, unit: unit)
  end

  let(:report_data) do
    {
      'range' => { 'from' => { 'generation' => 1 }, 'to' => { 'generation' => 2 } },
      'changed' => [
        {
          'identifier' => 'User',
          'type' => 'model',
          'status' => 'modified',
          'source_changes' => {
            'added_lines' => 2,
            'removed_lines' => 1,
            'hunks' => [{ 'after' => [6, 2], 'before' => [6, 1] }, { 'after' => [11, 1], 'before' => [11, 0] }]
          }
        }
      ]
    }
  end

  before do
    allow(repository).to receive(:graph_node).with('User', type: 'model').and_return({ 'identifier' => 'User' })
  end

  it 'surfaces changed methods whose published extents overlap source_changes hunks' do
    report = described_class.new(report_data, repository: repository)
    methods = report.changed_methods(report.changed.first)

    expect(methods.map { |m| [m.label, m.line] }).to eq([['full_name', 5], ['self.active', 10]])
  end
end
