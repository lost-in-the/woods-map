# frozen_string_literal: true

RSpec.describe WoodsMap::PassagePresenter do
  subject(:presenter) do
    described_class.new(passage, repository: repository, identifier: 'PostsController')
  end

  let(:filters) do
    {
      before: instance_double(WoodsMap::PassageFilter, kind: 'before', name: 'authenticate', conditional?: true),
      around: instance_double(WoodsMap::PassageFilter, kind: 'around', name: 'wrap_locale', conditional?: true),
      after: instance_double(WoodsMap::PassageFilter, kind: 'after', name: 'audit_log', conditional?: false),
      skipped: instance_double(WoodsMap::PassageFilter, kind: 'before', name: 'only_admin', conditional?: false)
    }
  end
  let(:passage) { build_passage(filters) }
  let(:repository) do
    instance_double(WoodsMap::Repository,
                    flow_failures: [{ 'entry_point' => 'PostsController#create', 'error' => 'timeout' }])
  end

  def build_passage(filter_map)
    locals = instance_double(WoodsMap::PartialLocals, flags: [:unused_local], published?: true)
    permitted = instance_double(WoodsMap::PermittedAttributes,
                                method_name: 'post_params', model_name: 'Post', model: { 'identifier' => 'Post' },
                                mismatches: [Struct.new(:name).new('rogue_param')], unverified: [],
                                writers_published?: true)
    facts = instance_double(WoodsMap::ActionFacts, params: [{ 'via' => 'post_params' }])
    instance_double(WoodsMap::Passage,
                    action: 'create', mailer?: false, resolved?: true,
                    filters: filter_map.values,
                    filters_for: filter_map.values_at(:before, :around, :after),
                    action_templates: [], templates: [], instance_variables_read: ['@post'],
                    facts: facts, flags: [:missing_ivar], missing_template_facts: [],
                    unresolved_renders: [], coverage_complete?: true,
                    partial_locals: locals, permitted_attributes: [permitted],
                    hidden_filter_counts: { 'framework' => 3, 'gem' => 1 })
  end

  it 'partitions filters and detects multiple conditional filters' do
    expect(presenter.before_and_around).to eq(filters.values_at(:before, :around))
    expect(presenter.after).to eq([filters[:after]])
    expect(presenter.skipped).to eq([filters[:skipped]])
    expect(presenter).to be_multiple_conditional_filters
  end

  it 'aggregates ivar, permitted-param, and partial-local warnings and flow gaps' do
    expect(presenter.param_flags).to eq([%w[rogue_param Post]])
    expect(presenter.warning_count).to eq(3)
    expect(presenter.flow_gap['error']).to eq('timeout')
    expect(presenter.limits_count).to eq(3)
  end

  it 'builds hidden origin rows only for origins present in the snapshot' do
    expect(presenter.hidden_origin_rows).to eq([
                                                 ['framework', 'framework', 3, 'hidden (Rails filters and procs)'],
                                                 ['gem', 'gem', 1, 'procs hidden']
                                               ])
  end
end
