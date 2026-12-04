# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::Callers do
  after { described_class.reset! }

  it 'skips non-caller unit types and reads eligible units without caching them on the repository' do
    repo = instance_double(WoodsMap::Repository,
                           generation_key: %w[gen-1 1],
                           units: [
                             { 'identifier' => 'users', 'type' => 'database_table' },
                             { 'identifier' => 'Order', 'type' => 'model' }
                           ])
    order_unit = { 'identifier' => 'Order', 'type' => 'model', 'metadata' => { 'references' => [] } }
    allow(repo).to receive(:read_unit_uncached).with('Order', type: 'model').and_return(order_unit)

    expect(described_class.for(repo).of('Order', 'model')).to eq([])
    expect(repo).to have_received(:read_unit_uncached).once
  end
end
