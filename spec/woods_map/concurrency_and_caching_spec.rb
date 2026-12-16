# frozen_string_literal: true

RSpec.describe 'Thread-safety, single-flight caching, and Guide SSE limits (#202)', type: :request do
  describe 'frozen and lean Erd cache' do
    before { WoodsMap::Erd.reset! }
    after { WoodsMap::Erd.reset! }

    it 'returns a frozen Erd with precomputed chunks/findings and no retained source_code' do
      erd = WoodsMap::Repository.open(FIXTURE_INDEX) { |repo| WoodsMap::Erd.for(repo) }
      expect(erd).to be_frozen
      expect(erd.chunks('namespace')).to be_frozen
      expect(erd.models.any? { |m| m.key?('source_code') }).to be(false)
      expect(erd.findings).to be_frozen
    end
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

  describe 'Guide::Store per-session locking and GuideStreamsController concurrency cap' do
    it 'exposes configurable guide_max_concurrent_streams and uses per-session store locks' do
      expect(WoodsMap.configuration.guide_max_concurrent_streams).to be_a(Integer).and be > 0
      dir = Dir.mktmpdir
      a = WoodsMap::Guide::Store.new(dir, WoodsMap::Guide::Store.generate_id)
      b = WoodsMap::Guide::Store.new(dir, WoodsMap::Guide::Store.generate_id)
      expect(a.send(:session_lock)).not_to be(b.send(:session_lock))
    ensure
      FileUtils.rm_rf(dir)
    end

    it 'rejects a stream with 429 when guide_max_concurrent_streams is reached' do
      WoodsMap.configuration.guide_enabled = true
      WoodsMap.configuration.guide_max_concurrent_streams = 1
      WoodsMap.configuration.guide_chat_factory = -> { raise 'Denied streams must not open a chat' }
      allow(WoodsMap::GuideStreamsController).to receive(:acquire_stream_slot).with(1).and_return(false)

      get '/woods/guide/questions/0123456789abcdef/stream'
      expect(response).to have_http_status(:too_many_requests)
      expect(WoodsMap::GuideStreamsController).to have_received(:acquire_stream_slot).with(1)
    end

    it 'refuses an unavailable Guide before attempting to acquire a stream slot' do
      WoodsMap.configuration.guide_enabled = true
      allow(WoodsMap::Guide).to receive(:ruby_supported?).and_return(false)
      allow(WoodsMap::GuideStreamsController).to receive(:acquire_stream_slot)

      get '/woods/guide/questions/0123456789abcdef/stream'
      expect(response).to have_http_status(:not_found)
      expect(WoodsMap::GuideStreamsController).not_to have_received(:acquire_stream_slot)
    end
  end
end
