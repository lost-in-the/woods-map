# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::PrimaryAction do
  it 'prefers routed RESTful actions over alphabetically earlier custom actions' do
    unit = {
      'type' => 'controller',
      'metadata' => {
        'actions' => %w[archive_draft show create],
        'routes' => { 'show' => [{ 'verb' => 'GET', 'path' => '/orders/:id' }],
                      'create' => [{ 'verb' => 'POST', 'path' => '/orders' }] }
      }
    }

    expect(described_class.pick(unit, %w[archive_draft show create])).to eq('show')
    expect(described_class.sort(unit, %w[archive_draft show create])).to eq(%w[show create archive_draft])
  end
end
