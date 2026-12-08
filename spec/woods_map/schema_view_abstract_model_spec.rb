# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WoodsMap::SchemaView do
  let(:abstract_model) do
    {
      'identifier' => 'ApplicationRecord',
      'type' => 'model',
      'file_path' => 'app/models/application_record.rb',
      'metadata' => { 'abstract_class' => true, 'table_name' => nil, 'associations' => [] }
    }
  end

  it 'treats abstract ActiveRecord base classes as tableless by design' do
    view = described_class.new(abstract_model)

    expect(view).to be_abstract
    expect(view.table_name).to be_nil
    expect(view.mermaid).to be_nil
    expect(view.facts).to eq([['abstract base class', 'no database table by design', 'model metadata']])
  end

  it 'excludes abstract models from Erd findings without flagging missing tables' do
    erd = WoodsMap::Erd.new(tables: [], models: [abstract_model])

    expect(erd.models).to be_empty
    expect(erd.findings.to_a).to be_empty
  end
end
