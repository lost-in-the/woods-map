# frozen_string_literal: true

# Synthetic published metadata: callback ownership is not an observed caller.
RSpec.describe WoodsMap::Lifecycle do
  let(:unit) do
    { 'identifier' => 'Post', 'source_code' => "def set_slug; end\ndef notify; end\n",
      'metadata' => { 'callbacks' => [
        { 'type' => 'before_save', 'filter' => 'set_slug', 'conditions' => { 'if' => ['title_changed?'] } },
        { 'type' => 'after_commit', 'filter' => 'notify',
          'side_effects' => { 'jobs_enqueued' => ['NotifyJob'] } }
      ] } }
  end

  it 'keeps the guard and commit boundary even when a producer sequence omits them' do
    allow(WoodsMap::WoodsDiagrams).to receive(:lifecycle).and_return("sequenceDiagram\n  App->>M: set_slug")
    lifecycle = described_class.new(unit)
    text = lifecycle.mermaid('create')
    expect(text).to include('opt if: title_changed?', 'App->>M: 1 · before_save set_slug',
                            'opt transaction commits', 'App->>M: 2 · after_commit notify', 'M-)A0: enqueues NotifyJob')
    expect(text.index('opt transaction commits')).to be < text.index('after_commit notify')
  end

  it 'keeps the published guard in lanes as well as the branching flowchart' do
    lifecycle = described_class.new(unit)
    expect(lifecycle.lanes('create')).to include('before_save set_slug · if: title_changed?', 'after commit')
    expect(lifecycle.flowchart('create')).to include('if: title_changed?', 'transaction commits')
    expect(lifecycle.steps('update').first.condition).to eq('if: title_changed?')
  end

  it 'joins both guard paths before branching on the transaction outcome' do
    unit['source_code'] += "def undo; end\n"
    unit['metadata']['callbacks'] << { 'type' => 'after_rollback', 'filter' => 'undo' }
    lifecycle = described_class.new(unit)
    chart = lifecycle.flowchart('create')

    expect(chart.lines.grep(/^  c1 .*->/).map(&:strip)).to eq(['c1 -->|yes| s1', 'c1 -.->|no| outcome'])
    expect(chart).to include('s1 --> outcome', 'outcome --> commit', 'outcome --> rollback',
                             'commit --> s2', 'rollback --> s3')
    expect(lifecycle.size('flowchart', 'create')).to eq(10)
  end

  it 'branches from the transaction outcome even without a before callback' do
    unit['source_code'] += "def undo; end\n"
    unit['metadata']['callbacks'] = [{ 'type' => 'after_commit', 'filter' => 'notify' },
                                     { 'type' => 'after_rollback', 'filter' => 'undo' }]
    lifecycle = described_class.new(unit)
    lanes = lifecycle.lanes('destroy')
    expect(lanes).to include('outcome["Transaction outcome"]', 'outcome -->|commit| s1', 'outcome -->|rollback| s2')
    expect(lanes).not_to include('s1 --> s2')
    expect(lifecycle.size('lanes', 'destroy')).to eq(3)
  end

  it 'connects a rollback-only chain without inventing a commit callback' do
    unit['source_code'] += "def undo; end\ndef restore; end\n"
    unit['metadata']['callbacks'] = %w[undo restore].map { |name| { 'type' => 'after_rollback', 'filter' => name } }
    lanes = described_class.new(unit).lanes('destroy')
    expect(lanes).to include('outcome -->|rollback| s1', 's1 --> s2')
    expect(lanes).not_to include('|commit|')
  end

  it 'still delegates a simple unconditional transaction chain' do
    unit['metadata']['callbacks'] = [{ 'type' => 'before_save', 'filter' => 'set_slug' }]
    allow(WoodsMap::WoodsDiagrams).to receive(:lifecycle).and_return("sequenceDiagram\n  App->>M: before_save set_slug")
    expect(described_class.new(unit).mermaid('create')).to eq("sequenceDiagram\n  App->>M: before_save set_slug")
  end

  it 'retains every async target inside the guarded commit callback and counts every message' do
    unit['metadata']['callbacks'].last['conditions'] = { 'unless' => ['muted?'] }
    unit['metadata']['callbacks'].last['side_effects']['mailers_triggered'] = ['NewsMailer']
    lifecycle = described_class.new(unit)
    expect(lifecycle.mermaid('create')).to include("opt transaction commits\n  opt unless: muted?",
                                                   'M-)A0: enqueues NotifyJob', 'M-)A1: mails NewsMailer')
    expect(lifecycle.sequence_size('create')).to eq(8)
  end

  it 'numbers callbacks by table step rather than renumbering async handoffs as callbacks' do
    unit['source_code'] += "def finalize; end\n"
    unit['metadata']['callbacks'] << { 'type' => 'after_commit', 'filter' => 'finalize' }
    text = described_class.new(unit).mermaid('create')
    expect(text).to include('App->>M: 3 · after_commit finalize')
    expect(text).not_to include('autonumber')
  end
end
