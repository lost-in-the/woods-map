# frozen_string_literal: true

RSpec.describe WoodsMap::Landscape do
  def landscape(index = WoodsMap::LandscapeIndex.path, &block)
    WoodsMap::Repository.open(index) { |repository| block.call(described_class.new(repository, system_name: 'Blog')) }
  end

  it 'groups units into the containers their metadata.container names (W-9)' do
    landscape do |l|
      expect(l).to be_attributed
      expect(l.containers.map(&:id)).to eq(%w[web jobs db_primary cache])
      web = l.containers.first
      expect(web.counts).to include('controller' => 2, 'route' => 3)
      expect(web.technology).to eq('Rails 8.0.0')
    end
  end

  it 'takes technologies from the BehavioralProfile unit and lists the external systems' do
    landscape do |l|
      expect(l.containers.find { |c| c.id == 'jobs' }.technology).to eq('solid_queue')
      expect(l.containers.find { |c| c.id == 'db_primary' }.technology).to eq('postgresql')
      expect(l.externals.map(&:name)).to eq(['Mail delivery', 'Object storage'])
      expect(l.externals.first.technology).to eq('smtp via Action Mailer')
    end
  end

  it 'counts published edges from a process to another container, and marks configured ones' do
    landscape do |l|
      to_db = l.relationships.find { |r| r.from == 'web' && r.to == 'db_primary' }
      expect(to_db).to have_attributes(label: 'references', mechanism: 'code_reference',
                                       edges: '2 code_reference', source: 'typed edges')
      expect(l.relationships.map(&:from)).not_to include('db_primary')
      expect(l.relationships.find { |r| r.to == 'cache' }).to have_attributes(source: 'BehavioralProfile')
    end
  end

  it 'labels configured BehavioralProfile relationships as configured with recorded technology' do
    landscape do |l|
      configured = l.relationships.select { |r| r.source == 'BehavioralProfile' }
      rows = configured.map { |r| [r.from, r.to, r.label, r.mechanism, r.edges] }
      expect(rows).to eq([
                           ['web', 'cache', 'configured', 'solid_cache_store', nil],
                           ['jobs', 'mail', 'configured', 'smtp via Action Mailer', nil],
                           ['web', 'storage', 'configured', 'Active Storage', nil]
                         ])
    end
  end

  it 'detects partial container attribution conservatively among applicable app unit types' do
    graph = {
      'nodes' => {
        'UsersController' => { 'type' => 'controller', 'container' => 'web' },
        'OrdersController' => { 'type' => 'controller' },
        'BehavioralProfile' => { 'type' => 'configuration' },
        'CreateUsers' => { 'type' => 'migration' }
      },
      'edges' => {}
    }
    repository = instance_double(WoodsMap::Repository, graph: graph)
    l = described_class.new(repository, system_name: 'Blog')
    expect([l.attributed?, l.partially_attributed?, l.unattributed_app_unit_count]).to eq([true, true, 1])
  end

  it 'reports no partial attribution when all applicable app units carry a container' do
    landscape do |l|
      expect([l.partially_attributed?, l.unattributed_app_unit_count]).to eq([false, 0])
    end
  end

  it 'does not invent configured mail delivery when mailers exist without BehavioralProfile delivery_method' do
    nodes = { 'UserMailer' => { 'type' => 'mailer', 'container' => 'jobs' },
              'NotifyJob' => { 'type' => 'job', 'container' => 'jobs' } }
    repository = instance_double(WoodsMap::Repository, graph: { 'nodes' => nodes, 'edges' => {} })
    allow(repository).to receive(:units).with(type: 'configuration').and_return([])
    allow(repository).to receive(:units).with(type: 'external_consumer').and_return([])
    l = described_class.new(repository, system_name: 'Blog')
    expect(l.mail_delivery_configured?).to be(false)
    expect(l.externals.find { |e| e.id == 'mail' }).to have_attributes(
      technology: 'Action Mailer (delivery method not established)', description: '1 mailer'
    )
    expect(l.relationships.select { |r| r.to == 'mail' }).to be_empty
  end

  it 'reports a generation without container attribution' do
    landscape(FIXTURE_INDEX) do |l|
      expect(l).not_to be_attributed
      expect(l.containers).to be_empty
    end
  end
end
