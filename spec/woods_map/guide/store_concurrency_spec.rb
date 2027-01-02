# frozen_string_literal: true

require 'timeout'
require 'tmpdir'

RSpec.describe WoodsMap::Guide::Store do
  let(:dir) { Dir.mktmpdir('guide-store') }
  let(:store) { described_class.new(dir, described_class.generate_id) }
  let(:turn) { store.add_turn('question' => 'Where is User?') }

  after { FileUtils.remove_entry(dir) }

  def during_update
    entered = Queue.new
    release = Queue.new
    writer = Thread.new do
      store.update_turn(turn['id']) do
        entered << true
        release.pop
      end
    end
    Timeout.timeout(5) { entered.pop }
    yield
  ensure
    release << true
    writer.value
  end

  it 'allows another session to write and read while a turn is being updated' do
    other = described_class.new(dir, described_class.generate_id)
    during_update do
      Timeout.timeout(3) do
        other.add_tokens(7)
        expect(other.tokens).to eq(7)
      end
    end
  end

  it 'claims one turn only once across separate store instances' do
    id = turn.fetch('id')
    stores = Array.new(6) { described_class.new(dir, store.id) }
    claims = stores.map { |session| Thread.new { session.claim(id) } }.map(&:value)
    expect(claims.compact.pluck('id')).to eq([id])
  end
end
