# frozen_string_literal: true

RSpec.describe WoodsMap::LandscapeContext do
  def actors
    [{ name: 'Author', description: 'writes posts', uses: 'signs in, writes posts' }, { 'name' => 'Reader' }]
  end

  def context(actors: self.actors)
    WoodsMap::Repository.open(WoodsMap::LandscapeIndex.path) do |repository|
      described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog'), actors: actors).tap(&:links)
    end
  end

  it 'takes people from the host, by symbol or string keys' do
    people = context.people
    expect(people.map(&:name)).to eq(%w[Author Reader])
    expect(people.first).to have_attributes(id: 'person_0', description: 'writes posts', uses: 'signs in, writes posts')
  end

  it 'links each person to the system and the system to the external systems the index records' do
    links = context.links.map { |link| [link.from, link.to, link.label, link.source] }
    expect(links).to include(
      ['person_0', 'system', 'signs in, writes posts', 'host'], %w[person_1 system uses host],
      ['system', 'mail', 'mail delivery configured', 'BehavioralProfile'],
      ['system', 'storage', 'object storage configured', 'BehavioralProfile']
    )
  end

  it 'draws people, the system and the external systems as a flowchart' do
    text = context.mermaid
    expect(text).to start_with('flowchart LR').and include('person_0(["«person»')
    expect(text).to include('system["«software system»', 'system -->|"mail delivery configured"| mail',
                            'system -->|"object storage configured"| storage')
    expect(text).to include('mail[["«external»').and include('person_0 -->|"signs in, writes posts"| system')
  end

  it 'labels declared external consumers as declared rather than observed reads' do
    repository = instance_double(WoodsMap::Repository, graph: { 'nodes' => {}, 'edges' => {} })
    allow(repository).to receive(:units).with(type: 'configuration').and_return([])
    allow(repository).to receive(:units).with(type: 'external_consumer').and_return([{ 'identifier' => 'Analytics' }])
    ctx = described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog'), actors: [])
    expect(ctx.links).to contain_exactly(
      have_attributes(from: 'ext_analytics', to: 'system', label: 'declared consumer', source: 'declared consumer')
    )
    expect(ctx.mermaid).to include('ext_analytics -->|"declared consumer"| system')
    expect(ctx.mermaid).not_to include('reads shared tables')
  end

  it 'labels mailers without BehavioralProfile delivery_method as delivery not established from mailer units' do
    graph = { 'nodes' => { 'UserMailer' => { 'type' => 'mailer', 'container' => 'jobs' } }, 'edges' => {} }
    repository = instance_double(WoodsMap::Repository, graph: graph)
    allow(repository).to receive(:units).with(type: 'configuration').and_return([])
    allow(repository).to receive(:units).with(type: 'external_consumer').and_return([])
    ctx = described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog'), actors: [])
    expect(ctx.links).to contain_exactly(
      have_attributes(from: 'system', to: 'mail', label: 'mailers indexed, delivery not established',
                      source: 'mailer units')
    )
    expect(ctx.mermaid).to include('system -->|"mailers indexed, delivery not established"| mail',
                                   '%% Static index evidence, not observed execution.')
    expect(ctx.mermaid).not_to include('mail delivery configured')
  end

  it 'has no people without the host naming them, and no Gemfile unit in the fixture' do
    c = context(actors: [])
    expect([c.people, c.gemfile?, c.runtime_gems]).to eq([[], false, []])
  end

  context 'with external services' do
    let(:service_graph) do
      {
        'nodes' => {
          'ChargesController' => { 'type' => 'controller', 'container' => 'web' },
          'SyncJob' => { 'type' => 'job', 'container' => 'jobs' }
        },
        'edges' => {
          'ChargesController' => [{ 'target' => 'Stripe', 'via' => 'service_call' }],
          'SyncJob' => [{ 'target' => 'Amazon S3', 'via' => 'service_call' }]
        }
      }
    end

    let(:service_gemfile) do
      {
        'metadata' => {
          'config_type' => 'gemfile',
          'external_services' => [
            { 'name' => 'Stripe', 'category' => 'payments', 'gems' => ['stripe'] },
            { 'name' => 'Sentry', 'category' => 'monitoring', 'gems' => ['sentry-ruby'] }
          ]
        }
      }
    end

    let(:service_context) do
      repository = instance_double(WoodsMap::Repository, graph: service_graph)
      allow(repository).to receive(:units).with(type: 'configuration').and_return([{ 'identifier' => 'Gemfile' }])
      allow(repository).to receive(:units).with(type: 'external_consumer').and_return([])
      allow(repository).to receive(:unit).with('Gemfile', type: 'configuration').and_return(service_gemfile)
      described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog'), actors: [])
    end

    it 'distinguishes declared-only services from indexed service_call edges' do
      links = service_context.links.map { |link| [link.from, link.to, link.label, link.source] }
      expect(links).to contain_exactly(
        ['system', 'svc_sentry', 'client declared', 'Gemfile'],
        ['system', 'svc_amazon_s3', 'indexed calls', 'service_call edges'],
        ['system', 'svc_stripe', 'indexed calls', 'Gemfile and service_call edges']
      )
    end

    it 'labels declared-only and called services distinctly in the context Mermaid diagram' do
      text = service_context.mermaid
      expect(text).to include('system -->|"client declared"| svc_sentry')
      expect(text).to include('system -->|"indexed calls"| svc_amazon_s3')
      expect(text).to include('system -->|"indexed calls"| svc_stripe')
      expect(text).not_to include('system -->|"calls"| svc_sentry')
    end
  end
end
