# frozen_string_literal: true

RSpec.describe WoodsMap::ComponentsDiagram do
  def build_components(count, with_top_level: true)
    list = Array.new(count) do |i|
      WoodsMap::Components::Component.new(name: "Area#{i}", members: [["Area#{i}::Thing", 'model']],
                                          types: { 'model' => 1 }, hub: ["Area#{i}::Thing", 'model'])
    end
    if with_top_level
      list << WoodsMap::Components::Component.new(name: 'Ungrouped', members: [%w[User model]],
                                                  types: { 'model' => 1 }, hub: %w[User model])
    end
    rels = [
      WoodsMap::Components::Relationship.new(from: 'Area0', to: 'Area1', edges: 12, vias: { 'code_reference' => 12 }),
      WoodsMap::Components::Relationship.new(from: 'Area0', to: 'Ungrouped', edges: 40,
                                             vias: { 'code_reference' => 40 })
    ]
    instance_double(WoodsMap::Components, group: 'namespace', components: list, relationships: rels)
  end

  it 'focuses large monoliths to LIMIT groups by coupling instead of refusing to render' do
    diagram = described_class.new(build_components(25))
    expect(diagram).to have_attributes(focused?: true, refusal: nil)
    expect(diagram.drawn_components.size).to eq(described_class::LIMIT)
    expect(diagram.drawn_components.first(3).map(&:name)).to include('Area0', 'Ungrouped')
    expect([diagram.scope_note, diagram.mermaid])
      .to match([include("Showing top #{described_class::LIMIT} of 26 groups by links"), start_with('flowchart LR')])
  end

  it 'excludes the ungrouped bucket when hide_ungrouped is enabled to surface cross-feature links' do
    diagram = described_class.new(build_components(5), hide_ungrouped: true)
    expect(diagram.ungrouped_present?).to be(true)
    expect(diagram.drawn_components.map(&:name)).not_to include('Ungrouped')
    expect(diagram.drawn_relationships.map { |r| [r.from, r.to] }).to eq([%w[Area0 Area1]])
    expect([diagram.scope_note, diagram.mermaid])
      .to match([include('Showing all 5 named groups (Ungrouped hidden)'), include('Area0', 'Area1', '==>')])
  end
end
