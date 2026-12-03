# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::CodeView do
  let(:concern_unit) do
    {
      'identifier' => 'Catalog::Formatting',
      'type' => 'concern',
      'file_path' => 'app/models/concerns/catalog/formatting.rb',
      'source_code' => "module Catalog::Formatting\n  def call\n    Ledger.format\n  end\nend\n",
      'metadata' => {
        'references' => [
          { 'line' => 3, 'column' => 4, 'length' => 6, 'target' => 'Ledger',
            'target_type' => 'model', 'kind' => 'constant', 'confidence' => 'verified' }
        ]
      }
    }
  end

  let(:model_unit) do
    source = <<~RUBY
      class Order
        include Catalog::Formatting
      end
      # ┌─ Included ───────────────────────┐
      # │ Included from: Catalog::Formatting
      # module Catalog::Formatting
      #   def call
      #     Ledger.format
      #   end
      # end
      # ── End Catalog::Formatting ────────
    RUBY
    {
      'identifier' => 'Order',
      'type' => 'model',
      'file_path' => 'app/models/order.rb',
      'source_code' => source,
      'metadata' => {
        'source_line_map' => [[1, 1, 3]],
        'inlined_concerns' => ['Catalog::Formatting'],
        'references' => []
      }
    }
  end

  let(:repository) do
    repo = instance_double(WoodsMap::Repository)
    allow(repo).to receive(:graph_node).and_return(nil)
    allow(repo).to receive(:unit).with('Catalog::Formatting', type: 'concern').and_return(concern_unit)
    allow(repo).to receive(:unit).with('Ledger', type: 'model')
                                 .and_return('identifier' => 'Ledger', 'type' => 'model', 'metadata' => {})
    repo
  end

  it 'links published constant references inside inlined concern blocks' do
    view = described_class.new(
      model_unit,
      lens: 'effective',
      references: WoodsMap::References.new(repository, model_unit),
      marginalia: WoodsMap::Marginalia.new(model_unit, lifecycle: nil, repository: repository),
      unit_path: ->(id, type) { "/woods/units/#{type}/#{id}" },
      repository: repository
    )

    concern_line = view.rows.find { |r| r.concern == 'Catalog::Formatting' && r.html.include?('Ledger') }
    expect(concern_line.html).to include('href="/woods/units/model/Ledger"')
  end
end
