# frozen_string_literal: true

RSpec.describe WoodsMap::MethodLine do
  let(:source) do
    <<~RUBY
      class Pricing
        if ENV['NEW_PRICING']
          def total
            42
          end
        else
          def total
            21
          end
        end

        def quote
          total
        end
      end
    RUBY
  end

  let(:unit) do
    {
      'identifier' => 'Pricing',
      'type' => 'service',
      'file_path' => 'app/services/pricing.rb',
      'source_code' => source,
      'metadata' => {
        'methods' => [
          { 'name' => 'total', 'kind' => 'instance', 'line' => 3, 'end_line' => 5,
            'visibility' => 'public', 'owner' => 'Pricing', 'candidate' => 'conditional' },
          { 'name' => 'total', 'kind' => 'instance', 'line' => 7, 'end_line' => 9,
            'visibility' => 'public', 'owner' => 'Pricing', 'candidate' => 'conditional' },
          { 'name' => 'quote', 'kind' => 'instance', 'line' => 12, 'end_line' => 14,
            'visibility' => 'public', 'owner' => 'Pricing' }
        ]
      }
    }
  end

  let(:repository) { instance_double(WoodsMap::Repository) }
  let(:call_site) { WoodsMap::Callers::Call.new(caller: 'OrdersController', caller_type: 'controller', line: 8) }

  it 'returns nil when only candidate alternatives exist for a method' do
    expect(described_class.new(repository, unit).call('total', kind: 'constant')).to be_nil
  end

  it 'resolves a definite entry even when an earlier candidate shares the same name' do
    with_definite = unit.merge(
      'metadata' => {
        'methods' => [
          { 'name' => 'total', 'kind' => 'instance', 'line' => 3, 'end_line' => 5,
            'visibility' => 'public', 'owner' => 'Pricing', 'candidate' => 'conditional' },
          { 'name' => 'total', 'kind' => 'instance', 'line' => 12, 'end_line' => 14,
            'visibility' => 'public', 'owner' => 'Pricing' }
        ]
      }
    )

    expect(described_class.new(repository, with_definite).call('total', kind: 'association'))
      .to eq(identifier: 'Pricing', type: 'service', line: 12)
  end

  it 'resolves definite methods in the same unit normally' do
    expect(described_class.new(repository, unit).call('quote', kind: 'association'))
      .to eq(identifier: 'Pricing', type: 'service', line: 12)
  end

  describe WoodsMap::CodeView do
    it 'attaches caller marginalia only to definite definitions, never to candidate branches' do
      view = described_class.new(
        unit, lens: :written, references: WoodsMap::References.new(repository, unit),
              marginalia: WoodsMap::Marginalia.new(unit, lifecycle: nil),
              unit_path: ->(id, type) { "/woods/units/#{type}/#{id}" },
              callers: { 'total' => [call_site], 'quote' => [call_site] }
      )
      notes = view.rows.select { |row| row.kind == :line && row.note }.to_h { |row| [row.label.to_i, row.note.text] }

      expect(notes[3]).to be_nil
      expect(notes[7]).to be_nil
      expect(notes[12]).to include('called from 1: OrdersController')
    end
  end

  describe WoodsMap::Outline do
    it 'labels candidate entries explicitly and omits caller counts on them' do
      href = ->(entry) { "#L#{entry['line']}" }
      items = described_class.new(unit, callers: { 'total' => [call_site], 'quote' => [call_site] },
                                        links: { method: href }).groups.first.items

      expect(items.map { |i| [i.text, i.own, i.href] })
        .to eq([['total', 'candidate (conditional)', '#L3'], ['total', 'candidate (conditional)', '#L7'],
                ['quote', '1 caller', '#L12']])
    end
  end

  describe WoodsMap::Since::Changed do
    it 'prefers definite method extents over candidate branches when checking whether a method changed' do
      definite = { 'name' => 'total', 'kind' => 'instance', 'line' => 12, 'end_line' => 14, 'owner' => 'Pricing' }
      candidate = { 'name' => 'total', 'kind' => 'instance', 'line' => 3, 'end_line' => 5,
                    'owner' => 'Pricing', 'candidate' => 'conditional' }
      changed = described_class.new(methods: [candidate], all_methods: [candidate, definite], marks: nil)

      expect(changed.method?('total', 'Pricing')).to be(false)
    end
  end
end
