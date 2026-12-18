# frozen_string_literal: true

RSpec.describe WoodsMap::UnitsIndex do
  let(:listing) do
    {
      'model' => [{ 'identifier' => 'User', 'file_path' => 'app/models/user.rb' }],
      'job' => []
    }
  end

  it 'marks an unknown requested type unavailable while keeping the input and all-types counts' do
    index = described_class.new(listing, type: 'unknown_type')

    expect([index.type, index.requested_type, index.unavailable_type?]).to eq([nil, 'unknown_type', true])
    expect([index.unit_count, index.type_counts]).to eq([1, { 'model' => 1, 'job' => 0 }])
  end

  it 'keeps a published empty type selected with zero items and no unavailable state' do
    index = described_class.new(listing, type: 'job')

    expect([index.type, index.requested_type, index.unavailable_type?]).to eq(['job', 'job', false])
    expect([index.list.items, index.list.total]).to eq([[], 0])
  end

  it 'does not mark an unfiltered or blank request as unavailable' do
    unfiltered = described_class.new(listing)
    blank = described_class.new(listing, type: '')

    expect([unfiltered.type, unfiltered.requested_type, unfiltered.unavailable_type?]).to eq([nil, nil, false])
    expect([blank.type, blank.unavailable_type?]).to eq([nil, false])
  end

  it 'preserves plural alias resolution and exact unit identity without marking unavailable' do
    index = described_class.new(listing, type: 'models')

    expect([index.type, index.requested_type, index.unavailable_type?]).to eq(['model', 'models', false])
    expect(index.list.items.pluck('identifier')).to eq(['User'])
  end
end
