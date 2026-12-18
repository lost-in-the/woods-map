# frozen_string_literal: true

require 'fileutils'
require 'tmpdir'

# Synthetic published index, exercised through the actual installed producer.
RSpec.describe WoodsMap::Lifecycle do
  let(:index_dir) { Dir.mktmpdir('woods-map-producer-async') }
  let(:jobs) { %w[NotifyJob AuditJob] }
  let(:mailers) { ['NewsMailer'] }

  before do
    skip 'This Woods has no diagram builders' unless WoodsMap::WoodsDiagrams.available?

    FileUtils.cp_r(File.join(FIXTURE_INDEX, '.'), index_dir)
    path = Dir.glob(File.join(index_dir, 'payloads', 'gen-1', 'models', '*.json')).find do |file|
      data = JSON.parse(File.read(file))
      data.is_a?(Hash) && data['identifier'] == 'User'
    end
    data = JSON.parse(File.read(path))
    data['source_code'] = "class User\n  def notify; end\nend\n"
    data['metadata']['callbacks'] = [{
      'type' => 'before_save', 'filter' => 'notify', 'conditions' => {},
      'side_effects' => { 'jobs_enqueued' => jobs, 'mailers_triggered' => mailers }
    }]
    File.write(path, JSON.generate(data))
  end

  after { FileUtils.remove_entry(index_dir) if File.directory?(index_dir) }

  def with_lifecycle
    WoodsMap::Repository.open(index_dir) do |repository|
      unit = repository.unit('User', type: 'model')
      yield described_class.new(unit, repository: repository), repository
    end
  end

  def rendered_size(text)
    text.lines.count { |line| line.match?(/^\s*participant /) } +
      text.lines.count { |line| line.match?(/^\s*\w+(?:->>|-\))\w+:/) }
  end

  it 'retains every target and the budget through the real producer boundary' do
    allow(Woods::Diagrams).to receive(:build).and_call_original
    with_lifecycle do |lifecycle, _repository|
      text = lifecycle.mermaid('create')
      expect(text).to include('NotifyJob', 'AuditJob', 'NewsMailer', 'before_save notify')
      expect([rendered_size(text), lifecycle.sequence_size('create'), lifecycle.over_budget?('create')])
        .to eq([9, 9, false])
    end
    expect(Woods::Diagrams).to have_received(:build).at_least(:once)
  end

  it 'matches the complete local fallback for the same unconditional published chain' do
    with_lifecycle do |lifecycle, _repository|
      text = lifecycle.mermaid('create')
      expect(text).to eq(lifecycle.local_mermaid('create'))
      expect(rendered_size(text)).to eq(lifecycle.sequence_size('create'))
    end
  end

  context 'when every target would exceed the sequence budget' do
    let(:jobs) { Array.new(74) { |i| "NotifyJob#{i}" } }
    let(:mailers) { [] }

    it 'counts the complete emitted sequence and refuses its actual size' do
      with_lifecycle do |lifecycle, _repository|
        text = lifecycle.mermaid('create')
        expect(rendered_size(text)).to eq(151)
        expect(lifecycle.sequence_size('create')).to eq(151)
        expect(lifecycle.over_budget?('create')).to be(true)
        expect(lifecycle.refusal('create')).to include('151 participants and messages')
      end
    end
  end
end
