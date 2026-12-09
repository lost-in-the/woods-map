# frozen_string_literal: true

RSpec.describe WoodsMap::ImpactReview do
  def review(focus, depth: 2)
    WoodsMap::Repository.open(FIXTURE_INDEX) do |repository|
      described_class.new(repository, WoodsMap::BlastRadius.new(repository, focus: focus, depth: depth))
    end
  end

  it 'runs the rules one generation allows and treats hubs as notes rather than blocking (#201)' do
    v = review('User')
    expect(v.findings.map { |f| [f.rule, f.severity, f.where] })
      .to contain_exactly(['key unit touched', 'note', 'User'], ['cycle entered', 'note', 'User'])
    expect(v.rules.size).to eq(10)
    expect(v.rules.count { |x| x.result.is_a?(Integer) }).to eq(5)
  end

  it 'names what the other rules need' do
    v = review('User')
    expect(v.rules.find { |x| x.name == 'foreign key dropped' }.result).to eq('needs a range')
    expect(v.rules.find { |x| x.name == 'filter chain changed' }.result).to eq('needs a range')
  end

  it 'runs the unassigned-ivar rule on the per-action facts, from the mailer or from its template' do
    [review('MailingListMailer', depth: 1), review('mailing_list_mailer/new_post.html.erb', depth: 1)].each do |v|
      finding = v.findings.find { |f| f.rule == 'template reads an unassigned @variable' }
      expect(finding.where).to eq('mailing_list_mailer/new_post.html.erb')
      expect(finding.evidence).to start_with('mailing_list_mailer/new_post.html.erb mentions @preferences')
    end
    rule = review('UsersController', depth: 1).rules.find { |x| x.name == 'template reads an unassigned @variable' }
    expect(rule.result).to include('incomplete')
  end

  describe 'shared risk policy (#201)' do
    let(:policy_repo) do
      graph = { 'nodes' => { 'Order' => { 'type' => 'model' }, 'SmallHub' => { 'type' => 'model' },
                             'LegacyJob' => { 'type' => 'job' }, 'NoRetryJob' => { 'type' => 'job' } },
                'reverse_via' => { 'Order' => [
                  { 'source' => 'LegacyJob', 'source_type' => 'job', 'via' => 'code_reference' },
                  { 'source' => 'NoRetryJob', 'source_type' => 'job', 'via' => 'code_reference' }
                ] }, 'pagerank' => {} }
      analysis = { 'hubs' => [{ 'identifier' => 'SmallHub', 'dependent_count' => 2 }], 'cycles' => [], 'bridges' => [] }
      instance_double(WoodsMap::Repository, graph: graph, graph_analysis: analysis, generation_number: 1,
                                            generation_key: ['impact policy spec'], units_with: nil)
    end

    before do
      order = { 'identifier' => 'Order', 'type' => 'model', 'metadata' => { 'callbacks' => [
        { 'type' => 'after_save', 'filter' => 'sync', 'side_effects' => { 'jobs_enqueued' => ['SyncJob'] } }
      ] } }
      allow(policy_repo).to receive(:unit).with('Order', type: 'model').and_return(order)
      allow(policy_repo).to receive(:unit).with('SmallHub', type: 'model').and_return(nil)
      allow(policy_repo).to receive(:unit).with('LegacyJob', type: 'job').and_return({ 'metadata' => {} })
      allow(policy_repo).to receive(:unit).with('NoRetryJob', type: 'job')
                                          .and_return({ 'metadata' => { 'resilience_source' => 'runtime' } })
    end

    it 'flags pre-commit job enqueues as blocking, ignores sub-floor hubs, and guards resilience_source' do
      v = described_class.new(policy_repo, WoodsMap::BlastRadius.new(policy_repo, focus: %w[Order SmallHub], depth: 1))
      expect(v.findings.map { |f| [f.rule, f.severity, f.where] })
        .to eq([['callback enqueues inside transaction', 'blocking', 'Order'],
                ['job without retry touched', 'note', 'NoRetryJob']])
      expect(v.gaps.find { |g| g.identifier == 'Order' }.severity).to eq('blocking')
    end
  end

  it 'lists the gaps where no test reaches the focus or a direct dependent' do
    v = review('User')
    expect(v.tests).to eq([])
    expect(v.gaps.map(&:text)).to contain_exactly('User has no mapped test', 'Micropost has no mapped test',
                                                  'Relationship has no mapped test',
                                                  'UsersController has no mapped test')
    expect(v.gaps.find { |g| g.text.start_with?('User ') }.severity).to eq('note')
  end

  it 'reports no unknowns when the index resolved everything, and the seven layers' do
    v = review('User')
    expect(v.unknowns).to eq([])
    expect(v.layers.size).to eq(7)
    expect(v.layers.first[1]).to include('gen 1')
  end

  describe 'scope by depth' do
    # Focus Gadget; Widget depends on it; ThingsController on Widget, two hops out.
    let(:graph) do
      { 'nodes' => { 'Gadget' => { 'type' => 'model' }, 'Widget' => { 'type' => 'model' },
                     'ThingsController' => { 'type' => 'controller' } },
        'reverse_via' => {
          'Gadget' => [{ 'source' => 'Widget', 'source_type' => 'model', 'via' => 'belongs_to' }],
          'Widget' => [{ 'source' => 'ThingsController', 'source_type' => 'controller', 'via' => 'code_reference' }],
          'ThingsController' => [{ 'source' => 'things_controller_spec.rb', 'source_type' => 'test_mapping',
                                   'via' => 'test_coverage' }]
        }, 'pagerank' => {} }
    end
    let(:analysis) do
      { 'unresolvable_routes' => [{ 'route' => 'GET /things/:id/archive', 'controller' => 'ThingsController' },
                                  { 'route' => 'GET /elsewhere', 'controller' => 'ElsewhereController' }],
        'volatile_dependencies' => [{ 'from' => 'ThingsController', 'to' => 'Widget', 'via' => 'code_reference' },
                                    { 'from' => 'Unrelated', 'to' => 'Other', 'via' => 'code_reference' }] }
    end
    let(:repository) do
      instance_double(WoodsMap::Repository, graph: graph, graph_analysis: analysis, unit: nil, generation_number: 1,
                                            generation_key: ['impact review spec'], units_with: nil)
    end

    def scoped(depth)
      described_class.new(repository, WoodsMap::BlastRadius.new(repository, focus: 'Gadget', depth: depth))
    end

    it 'maps tests to the units within the depth, nearest first' do
      expect(scoped(1).tests).to eq([])
      expect(scoped(2).tests.map { |t| [t.spec, t.reaches] }).to eq([['things_controller_spec.rb', '2 hops away']])
    end

    it 'keeps only the unresolvable routes and volatile edges that name a unit within the depth' do
      expect(scoped(1).unknowns.map(&:kind)).to eq(['volatile dependency'])
      expect(scoped(2).unknowns.map { |u| [u.kind, u.where] })
        .to contain_exactly(['unresolvable route', 'GET /things/:id/archive'],
                            ['volatile dependency', 'ThingsController → Widget'])
    end
  end
end
