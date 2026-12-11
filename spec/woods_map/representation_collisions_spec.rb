# frozen_string_literal: true

# Deterministic representation-collision guardrails (visualizers X11, X24, X30,
# X31, X32, X34 Twin Press pattern + WCAG 2.5.3 label-in-name). Each example
# constructs two distinct Rails states that a naive summary collapses and
# asserts that Woods Map exposes the difference without guessing host runtime.
RSpec.describe 'Representation collision guardrails', type: :request do
  describe 'X30 Observation Shutter: unindexed test coverage vs zero mapped tests' do
    let(:hubs) { [{ 'identifier' => 'Order', 'type' => 'model', 'dependent_count' => 8 }] }
    let(:unindexed) do
      build_hotspots(nodes: { 'Order' => { 'type' => 'model' }, 'User' => { 'type' => 'model' } }, reverse_via: {})
    end
    let(:indexed_zero) do
      build_hotspots(
        nodes: { 'Order' => { 'type' => 'model' }, 'User' => { 'type' => 'model' },
                 'spec/models/user_spec.rb' => { 'type' => 'test_mapping' } },
        reverse_via: { 'User' => [{ 'source' => 'spec/models/user_spec.rb', 'source_type' => 'test_mapping',
                                    'via' => 'test_coverage' }] }
      )
    end

    def build_hotspots(nodes:, reverse_via:)
      graph = { 'nodes' => nodes, 'edges' => {}, 'reverse_via' => reverse_via }
      analysis = { 'hubs' => hubs, 'bridges' => [], 'cycles' => [], 'orphans' => [], 'dead_ends' => [],
                   'undeclared_package_edges' => [] }
      WoodsMap::Hotspots.new(instance_double(WoodsMap::Repository, graph: graph, graph_analysis: analysis))
    end

    it 'separates a generation with no indexed test coverage from one with zero tests on a hub' do
      expect([unindexed.test_coverage_state, indexed_zero.test_coverage_state]).to eq(%i[not_indexed indexed])
      expect(unindexed.risks.first.why).to include('test coverage not indexed')
      expect(indexed_zero.risks.first.why).to include('no mapped test')
    end
  end

  describe 'X32 Closure Lattice: endpoint reach vs route redundancy in BlastRadius' do
    let(:single_edges) do
      { 'Focus' => [{ 'source' => 'A', 'source_type' => 'model', 'via' => 'belongs_to' }],
        'A' => [{ 'source' => 'Target', 'source_type' => 'model', 'via' => 'code_reference' }] }
    end
    let(:redundant_edges) do
      { 'Focus' => [
          { 'source' => 'A', 'source_type' => 'model', 'via' => 'belongs_to' },
          { 'source' => 'B', 'source_type' => 'model', 'via' => 'belongs_to' },
          { 'source' => 'D', 'source_type' => 'model', 'via' => 'code_reference' }
        ],
        'A' => [{ 'source' => 'Target', 'source_type' => 'model', 'via' => 'code_reference' }],
        'B' => [{ 'source' => 'Target', 'source_type' => 'model', 'via' => 'code_reference' }],
        'D' => [{ 'source' => 'Target', 'source_type' => 'model', 'via' => 'belongs_to' }] }
    end

    def target_record(reverse_via)
      nodes = %w[Focus A B D Target].index_with { { 'type' => 'model' } }
      repo = instance_double(WoodsMap::Repository, graph: { 'nodes' => nodes, 'reverse_via' => reverse_via },
                                                   graph_analysis: {})
      WoodsMap::BlastRadius.new(repo, focus: 'Focus', depth: 2).affected.find { |a| a.identifier == 'Target' }
    end

    it 'separates a single 2-hop dependency path from multiple redundant paths at identical distance' do
      single = target_record(single_edges)
      redundant = target_record(redundant_edges)

      expect([single.distance, redundant.distance]).to eq([2, 2])
      expect([single.path_count, redundant.path_count]).to eq([1, 3])
    end
  end

  describe 'X24 Flux Membrane: recent burst vs cooling trickle at identical heat level' do
    let(:heat) do
      commits = [
        { 'sha' => 'b1', 'date' => '2026-10-17T12:00:00Z' }, { 'sha' => 'b2', 'date' => '2026-10-17T06:00:00Z' },
        { 'sha' => 'b3', 'date' => '2026-10-16T12:00:00Z' }, { 'sha' => 't1', 'date' => '2026-09-27T12:00:00Z' },
        { 'sha' => 't2', 'date' => '2026-09-24T12:00:00Z' }, { 'sha' => 't3', 'date' => '2026-09-21T12:00:00Z' }
      ]
      table = instance_double(Woods::PublishedIndex::CommitTable,
                              commits: commits,
                              paths: { 'burst.rb' => %w[b1 b2 b3], 'trickle.rb' => %w[t1 t2 t3] })
      WoodsMap::PathHeat.new(table, now: Time.utc(2026, 10, 18, 12))
    end

    it 'separates a recent burst from an older 28-day trickle with the same commit count' do
      expect([heat.level('burst.rb'), heat.level('trickle.rb')]).to eq(%w[h3 h3])
      expect([heat.latest_age_days('burst.rb'), heat.latest_age_days('trickle.rb')]).to eq([1, 21])
      expect(heat.cadence('burst.rb')).to include('3 in 28d', 'latest 1d ago')
      expect(heat.cadence('burst.rb')).not_to eq(heat.cadence('trickle.rb'))
    end
  end

  describe 'X11 Hypergraph Reef: commit arity and excluded single-commit co-change counts' do
    it 'exposes how many single-commit co-changed units were filtered out as noise' do
      WoodsMap::Repository.open(FIXTURE_INDEX) do |repository|
        co = WoodsMap::UnitCoChanges.new(repository, repository.git_commits,
                                         ['app/jobs/application_job.rb'], own: %w[ApplicationJob job])
        expect(co.top(8).map(&:commits)).to all(be >= 2)
        expect(co.excluded_single_count).to be >= 0
      end
    end

    it 'separates focused pair commits from broad sweeping commits on HistoryTimeline' do
      WoodsMap::Repository.open(FIXTURE_INDEX) do |repository|
        timeline = WoodsMap::HistoryTimeline.new(
          repository, %w[job:ApplicationJob mailer:MailingListMailer], now: Time.utc(2026, 10, 18, 12)
        )
        event = timeline.events.first
        pair = timeline.pairs.first
        expect(event.arity).to eq(event.units.size)
        expect(pair.focused_shas.size + pair.broad_shas.size).to eq(pair.shas.size)
      end
    end
  end

  describe 'X31 Gate Order Hinge: COMMIT transaction boundary on Lifecycle ladder' do
    let(:order_unit) do
      source = <<~RUBY
        class Order < ApplicationRecord
          after_save :enqueue_early
          after_commit :enqueue_safe, on: :create
          after_commit :send_receipt, on: :create
          after_rollback :release_hold, on: :create
          def enqueue_early; end
          def enqueue_safe; end
          def send_receipt; end
          def release_hold; end
        end
      RUBY
      { 'identifier' => 'Order', 'type' => 'model', 'file_path' => 'app/models/order.rb', 'source_code' => source,
        'metadata' => { 'callbacks' => [
          { 'type' => 'after_save', 'filter' => 'enqueue_early', 'origin' => 'app',
            'side_effects' => { 'jobs_enqueued' => ['EarlyJob'] } },
          { 'type' => 'after_commit', 'filter' => 'enqueue_safe', 'origin' => 'app', 'on' => ['create'],
            'side_effects' => { 'jobs_enqueued' => ['SafeJob'] } },
          { 'type' => 'after_commit', 'filter' => 'send_receipt', 'origin' => 'app', 'on' => ['create'],
            'side_effects' => { 'mailers_triggered' => ['OrderMailer'] } },
          { 'type' => 'after_rollback', 'filter' => 'release_hold', 'origin' => 'app', 'on' => ['create'],
            'side_effects' => { 'jobs_enqueued' => ['ReleaseHoldJob'] } }
        ] } }
    end

    def fetch_order_lifecycle
      WoodsMap::Repository.open(FIXTURE_INDEX) do |repository|
        allow(repository).to receive(:unit).and_call_original
        allow(repository).to receive(:unit).with('Order', type: 'model').and_return(order_unit)
        allow(WoodsMap::Repository).to receive(:open).and_yield(repository)
        get '/woods/units/model/Order/lifecycle'
        html_response_document
      end
    end

    it 'draws COMMIT and ROLLBACK gates and distinguishes transaction vs commit async hops' do
      doc = fetch_order_lifecycle
      hops = doc.css('table[aria-label="Steps for create"] tbody tr.bnd')
      early = hops.find { |tr| tr.text.include?('EarlyJob') }
      safe = hops.find { |tr| tr.text.include?('SafeJob') }

      expect([doc.at_css('tr.commit-gate')&.text, doc.at_css('tr.rollback-gate')&.text])
        .to all(include('transaction'))
      expect([early.text, early[:class]])
        .to match([a_string_including('inside the transaction'), a_string_including('tx-warn')])
      expect(safe.text).to include('after commit')
    end

    it 'renders mailers_triggered and keeps after_rollback out of transaction warnings' do
      hops = fetch_order_lifecycle.css('table[aria-label="Steps for create"] tbody tr.bnd')
      mailer = hops.find { |tr| tr.text.include?('OrderMailer') }
      rollback = hops.find { |tr| tr.text.include?('ReleaseHoldJob') }

      expect(mailer&.text).to include('OrderMailer', 'after commit')
      expect(rollback.text).to include('rolls back')
      expect(rollback.text).not_to include('inside the transaction')
      expect(rollback[:class].to_s).not_to include('tx-warn')
    end
  end

  describe 'WCAG 2.5.3 label-content-name-mismatch chrome guardrail' do
    it 'keeps visible button and summary text inside each accessible name on the shell' do
      get '/woods/landscape/hotspots'
      mismatches = html_response_document
                   .css('.activity-rail button[aria-label], .bar button[aria-label], .bar summary[aria-label]')
                   .filter_map do |el|
                     visible = el.text.gsub(/\s+/, ' ').strip.downcase
                     next if visible.empty? || el['aria-label'].to_s.downcase.include?(visible)

                     "#{el.name}: #{visible.inspect} vs #{el['aria-label'].inspect}"
                   end
      expect(mismatches).to eq([])
    end
  end
end
