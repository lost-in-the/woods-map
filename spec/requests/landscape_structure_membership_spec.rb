# frozen_string_literal: true

require_relative '../support/synthetic_index'

# Desired contract for bounded Structure exact-membership browsing:
# every group (<=8 and >8) links to a paginated server-rendered exact-members
# view on Structure (preserving `group`), renders exact typed members across
# package, namespace, cluster, Views and Ungrouped groupings, excludes lookalike
# nonmembers, shows an honest empty state for unknown components, preserves
# unavailable package/cluster empty states and documented invalid-group fallback,
# and labels the hub-only graph action clearly as Key unit graph.
RSpec.describe 'Landscape structure exact component membership', type: :request do
  include WoodsMap::SyntheticIndex

  let(:root) { Pathname.new(Dir.mktmpdir('map-structure-membership')) }
  let(:billing_members) { build_billing_members }
  let(:lookalike_units) { build_lookalike_units }
  let(:view_units) { build_view_units }

  before do
    write_structure_index(root, billing_members, lookalike_units, view_units)
    WoodsMap.configuration.index_dir = root
  end

  after do
    FileUtils.remove_entry(root) if File.directory?(root)
  end

  def build_billing_members
    models = (1..8).map do |i|
      { 'identifier' => format('Billing::Invoice%02d', i), 'type' => 'model',
        'file_path' => format('packs/billing/app/models/invoice_%02d.rb', i),
        'package' => 'packs/billing', 'namespace' => 'Billing' }
    end
    controller = { 'identifier' => 'Billing::InvoicesController', 'type' => 'controller',
                   'file_path' => 'packs/billing/app/controllers/invoices_controller.rb',
                   'package' => 'packs/billing', 'namespace' => 'Billing' }
    job = { 'identifier' => 'ChargeRunner', 'type' => 'job',
            'file_path' => 'packs/billing/app/jobs/charge_runner.rb',
            'package' => 'packs/billing', 'namespace' => nil }
    models + [controller, job]
  end

  def build_lookalike_units
    [
      { 'identifier' => 'Billing::ShadowService', 'type' => 'service',
        'file_path' => 'packs/other/app/services/shadow_service.rb',
        'package' => 'packs/other', 'namespace' => 'Billing' },
      { 'identifier' => 'BillingArchive', 'type' => 'model',
        'file_path' => 'packs/other/app/models/billing_archive.rb',
        'package' => 'packs/other', 'namespace' => nil },
      { 'identifier' => 'PacksBillingHelper', 'type' => 'helper',
        'file_path' => 'packs/other/app/helpers/packs_billing_helper.rb',
        'package' => 'packs/other', 'namespace' => nil }
    ]
  end

  def build_view_units
    [
      { 'identifier' => 'billing/invoices/show.html.erb', 'type' => 'view_template',
        'file_path' => 'packs/other/app/views/billing/invoices/show.html.erb',
        'package' => 'packs/other', 'namespace' => nil },
      { 'identifier' => 'gem/ignored.html.erb', 'type' => 'view_template',
        'file_path' => '/gems/external/app/views/gem/ignored.html.erb',
        'package' => 'packs/other', 'namespace' => nil }
    ]
  end

  def cluster_fixture
    [{ 'name' => 'Revenue', 'hub' => 'Billing::Invoice01',
       'members' => %w[Billing::Invoice01 ChargeRunner Billing::InvoicesController],
       'typed_members' => [{ 'identifier' => 'Billing::Invoice01', 'type' => 'model' },
                           { 'identifier' => 'ChargeRunner', 'type' => 'job' },
                           { 'identifier' => 'Billing::InvoicesController', 'type' => 'controller' }],
       'member_count' => 3, 'entry_points' => ['Billing::InvoicesController'], 'boundary_edges' => [],
       'types' => { 'model' => 1, 'job' => 1, 'controller' => 1 } }]
  end

  def write_structure_index(dir, members, lookalikes, views)
    all = members + lookalikes + views
    write_synthetic_index(dir, all.group_by { |unit| "#{unit['type']}s" })
    payload = dir.join('payloads/gen-1')
    WoodsMap::LandscapeIndex.patch(payload.join('dependency_graph.json').to_s) do |graph|
      all.each do |unit|
        graph['nodes'][unit['identifier']].merge!('package' => unit['package'], 'namespace' => unit['namespace'])
      end
      graph.merge('pagerank' => { 'Billing::Invoice01' => 0.9 }, 'edges' => {})
    end
    payload.join('graph_analysis.json').write(JSON.generate('domain_clusters' => cluster_fixture))
  end

  def fetch_document(path, params: {})
    get path, params: params
    expect(response).to have_http_status(:ok)
    html_response_document
  end

  def row_for(document, name)
    document.css('table[aria-label="Code structure groups"] tbody tr:not(.sub)').find do |tr|
      tr.at_css('td:nth-child(2) b')&.text == name
    end
  end

  def detail_row_for(document, name)
    row = row_for(document, name)
    document.at_css("tr.sub[data-for='#{row['id']}']") || row.next_element
  end

  def billing_overview_parts(document)
    row = row_for(document, 'packs/billing')
    href = detail_row_for(document, 'packs/billing').at_css('.struct-more a')&.[]('href')
    { graph_label: row.css('td').last.text.squish, browse_path: href && URI.parse(href).path,
      browse_query: href ? query_for(href) : nil, browse_href: href }
  end

  def query_for(href)
    URI.decode_www_form(URI.parse(href).query.to_s).to_h
  end

  def member_links(document)
    document.css('section#component-members table tbody tr td:first-child a').map do |link|
      match = URI.parse(link['href']).path.match(%r{\A/woods/units/([^/]+)/(.+)\z})
      [CGI.unescape(match[2]), match[1]]
    end
  end

  def back_link_query(section)
    link = section.css('a').find do |a|
      URI.parse(a['href']).path == '/woods/landscape/components' && !query_for(a['href']).key?('component')
    end
    link ? query_for(link['href']) : nil
  end

  def section_summary(document)
    section = document.at_css('section#component-members')
    return { members: [] } unless section

    pager = section.at_css('nav.pager')
    { heading: section.at_css('h2')&.text.to_s.squish, back_query: back_link_query(section),
      pager: pager&.text.to_s.squish, next_href: pager&.at_css('a[rel=next]')&.[]('href'),
      prev_href: pager&.at_css('a[rel=prev]')&.[]('href'), members: member_links(document) }
  end

  def browse_both_pages(browse_href)
    first = section_summary(fetch_document(browse_href))
    second = first[:next_href] ? section_summary(fetch_document(first[:next_href])) : { members: [] }
    {
      heading: first[:heading], back_query: first[:back_query], pager1: first[:pager], pager2: second[:pager],
      next_query: first[:next_href] && query_for(first[:next_href]),
      prev_query: second[:prev_href] && query_for(second[:prev_href]),
      members: first[:members] + second[:members]
    }
  end

  def expected_browse_contract
    { heading: a_string_including('packs/billing', '10'), back_query: include('group' => 'package'),
      pager1: a_string_including('1 to 6 of 10 units, page 1 of 2.'),
      next_query: include('group' => 'package', 'component' => 'packs/billing', 'page' => '2'),
      pager2: a_string_including('7 to 10 of 10 units, page 2 of 2.'),
      prev_query: include('group' => 'package', 'component' => 'packs/billing', 'page' => '1') }
  end

  it 'browses exact paginated package members from Structure, preserves typed identity and excludes lookalikes' do
    stub_const('WoodsMap::Components::MEMBERS_PER_PAGE', 6)
    overview = billing_overview_parts(fetch_document('/woods/landscape/components', params: { group: 'package' }))
    browse = browse_both_pages(overview[:browse_href])

    expect(overview).to include(graph_label: a_string_including('Key unit graph'),
                                browse_path: '/woods/landscape/components',
                                browse_query: include('group' => 'package', 'component' => 'packs/billing'))
    expect(browse).to include(expected_browse_contract)
    expect(browse[:members]).to match_array(billing_members.map { |unit| [unit['identifier'], unit['type']] })
    expect(browse[:members].map(&:first)).not_to include(*lookalike_units.pluck('identifier'))
  end

  it 'reopens the selected package member page from its Share URL' do
    stub_const('WoodsMap::Components::MEMBERS_PER_PAGE', 6)
    original = fetch_document('/woods/landscape/components',
                              params: { group: 'package', component: 'packs/billing', page: 2, private_note: 'omit' })
    href = original.at_css('[data-share-target="copyUrl"]')['data-copy-text-value']
    expect(query_for(href)).to eq('group' => 'package', 'component' => 'packs/billing', 'page' => '2')

    reopened = section_summary(fetch_document(URI.parse(href).request_uri))
    expect(reopened).to include(heading: a_string_including('packs/billing'),
                                pager: a_string_including('page 2 of 2'), members: member_links(original))
  end

  it 'serves exact package members directly on the component selector without depending on link labels' do
    document = fetch_document('/woods/landscape/components',
                              params: { group: 'package', component: 'packs/billing' })
    members = member_links(document)
    expect(members).to match_array(billing_members.map { |unit| [unit['identifier'], unit['type']] })
    expect(members.map(&:first)).not_to include(*lookalike_units.pluck('identifier'))
  end

  it 'offers the exact-members browse link even for groups with eight or fewer units' do
    document = fetch_document('/woods/landscape/components', params: { group: 'package' })
    href = detail_row_for(document, 'packs/other').at_css('.struct-more a')&.[]('href')
    expect(URI.parse(href).path).to eq('/woods/landscape/components')
    expect(query_for(href)).to include('group' => 'package', 'component' => 'packs/other')
  end

  it 'browses exact namespace members and excludes lookalike top-level units' do
    document = fetch_document('/woods/landscape/components', params: { group: 'namespace', component: 'Billing' })
    members = member_links(document)
    expected = (billing_members + lookalike_units).select { |u| u['namespace'] == 'Billing' }
                                                  .map { |u| [u['identifier'], u['type']] }
    expect(members).to match_array(expected)
    expect(members.map(&:first)).not_to include('BillingArchive', 'ChargeRunner', 'PacksBillingHelper')
  end

  it 'browses exact Ungrouped and Views members under namespace grouping' do
    ungrouped = member_links(fetch_document('/woods/landscape/components',
                                            params: { group: 'namespace', component: 'Ungrouped' }))
    views = member_links(fetch_document('/woods/landscape/components',
                                        params: { group: 'namespace', component: 'Views' }))
    expect(ungrouped).to contain_exactly(%w[ChargeRunner job], %w[BillingArchive model], %w[PacksBillingHelper helper])
    expect(views).to eq([['billing/invoices/show.html.erb', 'view_template']])
  end

  it 'browses exact domain cluster members and (no cluster) members separately' do
    revenue = member_links(fetch_document('/woods/landscape/components',
                                          params: { group: 'cluster', component: 'Revenue' }))
    unclustered = member_links(fetch_document('/woods/landscape/components',
                                              params: { group: 'cluster', component: '(no cluster)' }))
    expect(revenue).to contain_exactly(%w[Billing::Invoice01 model], %w[ChargeRunner job],
                                       %w[Billing::InvoicesController controller])
    expect(unclustered.map(&:first)).not_to include('Billing::Invoice01', 'ChargeRunner', 'Billing::InvoicesController')
    expect(unclustered).to include(%w[Billing::ShadowService service], %w[BillingArchive model])
  end

  it 'shows an honest empty state for an unknown component without displaying another group membership' do
    document = fetch_document('/woods/landscape/components', params: { group: 'package', component: 'packs/missing' })
    section = document.at_css('section#component-members')
    expect(section.at_css('.empty-state').text).to include('Group not found in this snapshot', 'packs/missing')
    expect(section.at_css('table')).to be_nil
    expect(back_link_query(section)).to include('group' => 'package')
  end

  it 'preserves explicit unavailable package and cluster empty states without falling back' do
    WoodsMap.configuration.index_dir = WoodsMap::LandscapeIndex.path
    no_pkg = fetch_document('/woods/landscape/components', params: { group: 'package', component: 'packs/billing' })
    expect(no_pkg.at_css('.empty-state').text).to include('No Packwerk packages in this snapshot')
    expect(no_pkg.at_css('section#component-members')).to be_nil

    WoodsMap.configuration.index_dir = FIXTURE_INDEX
    no_cluster = fetch_document('/woods/landscape/components', params: { group: 'cluster', component: 'Revenue' })
    expect(no_cluster.at_css('.empty-state').text).to include('No domain clusters in this snapshot')
    expect(no_cluster.at_css('section#component-members')).to be_nil
  end

  it 'keeps the documented fallback for an invalid group parameter' do
    document = fetch_document('/woods/landscape/components', params: { group: 'invalid' })
    expect(document.at_css('[aria-label="Group components by"] a[aria-current=true]').text).to eq('package')
  end

  it 'preserves the active valid group on the Structure tab link' do
    document = fetch_document('/woods/landscape/components', params: { group: 'namespace' })
    tab = document.at_css('nav[aria-label="Landscape tabs"] a[aria-current=page]')
    expect(query_for(tab['href'])).to include('group' => 'namespace')
  end

  it 'uses evidence-scoped wording when a namespace has no recorded base-file mapping' do
    document = fetch_document('/woods/landscape/components', params: { group: 'namespace' })
    detail = detail_row_for(document, 'Billing')
    expect(detail.text).to include('Base file data unavailable')
      .and not_include('directory namespace (no base file)')
      .and not_include('Base file not indexed')
  end
end
