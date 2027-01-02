# frozen_string_literal: true

RSpec.describe WoodsMap::GenerationLocks do
  it 'allows a separate generation to build while another key is in use' do
    locks = described_class.new
    expect(locks.synchronize(['first']) { locks.synchronize(['second']) { :built } }).to eq(:built)
  end

  describe 'frozen FileTree cache' do
    before { WoodsMap::FileTree.reset! }
    after { WoodsMap::FileTree.reset! }

    it 'returns a frozen FileTree with precomputed rows' do
      tree = WoodsMap::Repository.open(FIXTURE_INDEX) { |repo| WoodsMap::FileTree.for(repo) }
      expect(tree).to be_frozen
      expect(tree.rows).to be_frozen
    end
  end

  describe 'single-flight Callers.for and FreshnessCache.fetch' do
    before do
      WoodsMap::Callers.reset!
      WoodsMap::FreshnessCache.reset!
    end

    after do
      WoodsMap::Callers.reset!
      WoodsMap::FreshnessCache.reset!
    end

    it 'computes Callers.build once across concurrent threads for the same generation' do
      builds = 0
      mu = Mutex.new
      repo = instance_double(WoodsMap::Repository, generation_key: ['sf-callers'])
      allow(WoodsMap::Callers).to receive(:build).with(repo) do
        mu.synchronize { builds += 1 }
        sleep 0.05
        WoodsMap::Callers.new({})
      end

      results = Array.new(4) { Thread.new { WoodsMap::Callers.for(repo) } }.map(&:value)
      expect(builds).to eq(1)
      expect(results.uniq.size).to eq(1)
      expect(results.first).to be_frozen
    end

    it 'allows another attempt after a failed freshness check' do
      key = ['retry']
      expect { WoodsMap::FreshnessCache.fetch(key) { raise IOError } }.to raise_error(IOError)
      expect(WoodsMap::FreshnessCache.fetch(key) { { 'status' => 'fresh' } }).to eq('status' => 'fresh')
    end

    def overlapping_checks
      started, finish = Array.new(2) { Queue.new }
      calls = 0
      fetch = lambda do
        WoodsMap::FreshnessCache.fetch(['slow']) do
          calls += 1
          started << true
          finish.pop if calls == 1
          { 'status' => 'fresh' }
        end
      end
      first = Thread.new(&fetch)
      Timeout.timeout(5) { started.pop }
      waiter = Thread.new(&fetch)
      Timeout.timeout(5) { Thread.pass until waiter.status == 'sleep' }
      yield
      finish << true
      [first.value, waiter.value, calls]
    ensure
      finish << true
      [first, waiter].compact.each(&:join)
    end

    it 'shares a slow scan with a waiter for a full TTL after publication' do
      now = Time.current
      allow(Time).to receive(:current) { now }
      first, waiter, calls = overlapping_checks { now += WoodsMap::FreshnessCache::TTL + 1 }
      expect(waiter).to equal(first)
      expect(calls).to eq(1)
      now += WoodsMap::FreshnessCache::TTL
      expect(WoodsMap::FreshnessCache.fetch(['slow']) { first.dup }).not_to equal(first)
    end

    it 'computes FreshnessCache.fetch once across concurrent threads for the same key' do
      calls = 0
      mu = Mutex.new
      compute = lambda do
        mu.synchronize { calls += 1 }
        sleep 0.05
        { 'status' => 'fresh' }
      end
      results = Array.new(4) { Thread.new { WoodsMap::FreshnessCache.fetch(['sf-fresh'], &compute) } }.map(&:value)
      expect([calls, results.uniq]).to eq([1, [{ 'status' => 'fresh' }]])
    end
  end
end
