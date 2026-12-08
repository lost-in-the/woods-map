# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::Components do
  let(:graph) do
    {
      'nodes' => {
        'Auth' => { 'type' => 'poro', 'file_path' => 'app/lib/auth.rb', 'namespace' => nil },
        'Auth::Token' => { 'type' => 'service', 'file_path' => 'app/services/auth/token.rb', 'namespace' => 'Auth' },
        'Billing::Invoice' => { 'type' => 'model', 'file_path' => 'app/models/billing/invoice.rb',
                                'namespace' => 'Billing' },
        'Catalog::Item' => { 'type' => 'model', 'file_path' => 'app/models/catalog/item.rb',
                             'namespace' => 'Catalog' },
        'ApplicationController' => { 'type' => 'controller',
                                     'file_path' => 'app/controllers/application_controller.rb', 'namespace' => nil },
        'OrdersController' => { 'type' => 'controller', 'file_path' => 'app/controllers/orders_controller.rb',
                                'namespace' => nil },
        'LedgersController' => { 'type' => 'controller', 'file_path' => 'app/controllers/ledgers_controller.rb',
                                 'namespace' => nil }
      },
      'namespace_files' => { 'Billing' => 'app/models/billing.rb' },
      'reverse_via' => {
        'ApplicationController' => [
          { 'source' => 'OrdersController', 'source_type' => 'controller', 'via' => 'inheritance' },
          { 'source' => 'LedgersController', 'source_type' => 'controller', 'via' => 'inheritance' }
        ]
      },
      'edges' => {},
      'pagerank' => {}
    }
  end

  let(:repository) do
    instance_double(WoodsMap::Repository, graph: graph, graph_analysis: {})
  end

  let(:structure) { described_class.new(repository, group: 'namespace') }

  it 'folds a top-level unit matching an active namespace into that group as root_unit' do
    auth = structure.components.find { |c| c.name == 'Auth' }
    ungrouped = structure.components.find { |c| c.name == 'Ungrouped' }

    expect(auth.root_unit).to eq(%w[Auth poro])
    expect(auth.members).to include(%w[Auth poro], %w[Auth::Token service])
    expect(ungrouped.members).not_to include(%w[Auth poro])
  end

  it 'exposes namespace_files root_file when no root unit is indexed' do
    billing = structure.components.find { |c| c.name == 'Billing' }
    catalog = structure.components.find { |c| c.name == 'Catalog' }

    expect(billing.root_unit).to be_nil
    expect(billing.root_file).to eq('app/models/billing.rb')
    expect(catalog.root_unit).to be_nil
    expect(catalog.root_file).to be_nil
  end

  it 'lists application-owned base classes with two or more direct subclasses' do
    expect(structure.base_classes.map(&:identifier)).to eq(['ApplicationController'])
    expect(structure.base_classes.first.subclasses)
      .to eq([%w[LedgersController controller], %w[OrdersController controller]])
  end
end
