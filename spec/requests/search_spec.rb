# frozen_string_literal: true

RSpec.describe 'Search', type: :request do
  it 'finds units by name with a type filter in the rail' do
    get '/woods/search', params: { q: 'user', in: 'name' }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('href="/woods/units/model/User"')
    expect(response.body).to include('href="/woods/units/controller/UsersController"')
    expect(response.body).to include('name="types[]" value="model"')
  end

  it 'searches code and shows the matching lines as snippets with line links' do
    get '/woods/search', params: { q: 'remember_token', in: 'code' }
    expect(response.body).to include('<mark>remember_token</mark>').and include('href="/woods/units/model/User#L36"')
    expect(response.body).to include('class="snip codeview"')
  end

  it 'searches paths' do
    get '/woods/search', params: { q: 'microposts/', in: 'path' }
    expect(response.body).to include('app/views/microposts/_micropost.html.erb')
  end

  it 'keeps the frame on an empty result and names the nearest names' do
    get '/woods/search', params: { q: 'Userz', in: 'name' }
    expect(response.body).to include('Nothing matches &quot;Userz&quot;')
    expect(response.body).to include('Nearest names: <a href="/woods/units/model/User">User</a>')
  end

  it 'answers the palette with grouped hits and completeness' do
    get '/woods/search/palette', params: { q: 'user' }
    json = response.parsed_body
    expect(json['groups'].pluck('name')).to include('units', 'routes', 'tables', 'files')
    tables = json['groups'].find { |g| g['name'] == 'tables' }
    expect(tables['items'].first).to include('identifier' => 'table:users', 'type' => 'database_table')
    expect(json['complete']).to be(true)
  end

  # A code search that stopped at the scan budget says so, names how
  # much it read, and never claims to have searched every unit.
  it 'says why an empty code search stopped instead of claiming it searched everything' do
    partial = { 'results' => [], 'partial' => true,
                'scan' => { 'scanned_units' => 500, 'candidate_units' => 8_000 },
                'completeness' => { 'status' => 'partial', 'reason' => 'scan_budget' } }
    allow_any_instance_of(WoodsMap::Repository).to receive(:search).and_return(partial) # rubocop:disable RSpec/AnyInstance
    get '/woods/search', params: { q: 'deliver_later', in: 'code' }
    text = html_response_document.at_css('main').text.gsub(/\s+/, ' ')

    expect(text).to include("stopped after reading 500 of 8000 units' source (scan budget), " \
                            'so a match may still exist')
    expect(text).not_to include('Searched the source of all')
    expect(text).not_to include('code search for full text')
    expect(text).to include('Try name search or path search.')
  end

  # A path result names the units that own the file.
  it 'links each path result to the units that own the file' do
    get '/woods/search', params: { q: 'app/models/user.rb', in: 'path' }
    row = html_response_document.css('table[aria-label="Search results"] tbody tr').first

    expect(row.at_css('a[href="/woods/units/model/User"]')).to be_present
    expect(row.text).to include('model')
  end

  # The exact name leads the name results.
  it 'puts the exact name first in name search' do
    get '/woods/search', params: { q: 'user', in: 'name' }
    first = html_response_document.at_css('table[aria-label="Search results"] tbody tr a[href^="/woods/units/"]')
    expect(first['href']).to eq('/woods/units/model/User')
  end

  it 'renders upfront type filter pills, namespace grouping, and header submit button' do
    get '/woods/search', params: { q: 'user', in: 'name', group: 'namespace' }
    expect(response).to have_http_status(:ok)
    expect(response.body).to include('search-type-pills')
    expect(response.body).to include('search-ns-head')
    expect(response.body).to include('button class="search-icon search-submit" type="submit"')
  end

  it 'preserves query, type filters, and namespace grouping across mode controls while resetting page' do
    get '/woods/search', params: { q: 'user', in: 'name', types: %w[model controller], group: 'namespace', page: '2' }
    expect(response).to have_http_status(:ok)

    mode_params = html_response_document.css('[role="group"][aria-label="in"] a').to_h do |link|
      uri = URI.parse(link['href'])
      [link.text.strip, [uri.path, parse_query(uri.query)]]
    end
    expected = %w[name code path].index_with do |mode|
      ['/woods/search', { 'q' => ['user'], 'in' => [mode],
                          'types[]' => %w[model controller], 'group' => ['namespace'] }]
    end
    expect(mode_params).to eq(expected)
  end

  it 'preserves search state across empty-state clear-filter and alternative-mode links' do
    get '/woods/search', params: { q: 'Userz', in: 'name', types: ['model'], group: 'namespace', page: '2' }
    expect(response).to have_http_status(:ok)

    links = html_response_document.css('.empty-state a[href^="/woods/search"]').to_h do |link|
      uri = URI.parse(link['href'])
      [link.text.strip, parse_query(uri.query)]
    end
    expect(links).to eq(
      'clear filter' => { 'q' => ['Userz'], 'in' => ['name'], 'group' => ['namespace'] },
      'code search' => { 'q' => ['Userz'], 'in' => ['code'], 'types[]' => ['model'], 'group' => ['namespace'] },
      'path search' => { 'q' => ['Userz'], 'in' => ['path'], 'types[]' => ['model'], 'group' => ['namespace'] }
    )
  end

  it 'distinguishes an incomplete empty search heading from a complete zero result' do
    partial = { 'results' => [], 'partial' => true,
                'scan' => { 'scanned_units' => 500, 'candidate_units' => 8_000 },
                'completeness' => { 'status' => 'partial', 'reason' => 'scan_budget' } }
    allow_any_instance_of(WoodsMap::Repository).to receive(:search).and_return(partial) # rubocop:disable RSpec/AnyInstance
    get '/woods/search', params: { q: 'deliver_later', in: 'code' }

    heading = html_response_document.at_css('.empty-state h2').text.strip
    expect(heading).to eq('Search incomplete: no matches found for "deliver_later"')
    expect(heading).not_to include('Nothing matches')
  end

  it 'carries type filters and namespace grouping through path mode back to name search' do
    get '/woods/search', params: { q: 'user', in: 'path', types: ['model'], group: 'namespace' }
    expect(response.body).to include('app/controllers/users_controller.rb')

    name_href = html_response_document.css('[role="group"][aria-label="in"] a')
                                      .find { |a| a.text.strip == 'name' }['href']
    expect(parse_query(URI.parse(name_href).query)).to eq(
      'q' => ['user'], 'in' => ['name'], 'types[]' => ['model'], 'group' => ['namespace']
    )
    get name_href
    expect(html_response_document.css('h3.search-ns-head')).to be_present
  end

  it 'preserves search state across type pills, group toggle, and rail filter form' do
    get '/woods/search', params: { q: 'user', in: 'name', types: ['model'], group: 'namespace', page: '2' }
    doc = html_response_document

    all_pill = parse_query(URI.parse(doc.at_css('.search-type-pills a')['href']).query)
    flat_link = doc.css('[aria-label="Group results"] a').find { |a| a.text.strip == 'Flat' }
    hidden = doc.css('nav[aria-label="Search filters"] input[type="hidden"]').to_h { |i| [i['name'], i['value']] }

    expect(all_pill).to eq('q' => ['user'], 'in' => ['name'], 'group' => ['namespace'])
    expect(parse_query(URI.parse(flat_link['href']).query)).to eq(
      'q' => ['user'], 'in' => ['name'], 'types[]' => ['model']
    )
    expect(hidden).to eq('q' => 'user', 'in' => 'name', 'group' => 'namespace')
  end

  it 'preserves query, mode, type filters, and namespace grouping in pagination links' do
    many = (1..60).map { |i| { 'identifier' => "Catalog::Item#{i}", 'type' => 'model' } }
    allow_any_instance_of(WoodsMap::Repository).to receive(:search).and_return( # rubocop:disable RSpec/AnyInstance
      'results' => many, 'completeness' => { 'status' => 'complete', 'reason' => 'exhausted' }
    )
    get '/woods/search', params: { q: 'Item', in: 'name', types: ['model'], group: 'namespace' }

    next_href = html_response_document.at_css('nav.pager a[rel="next"]')['href']
    expect(parse_query(URI.parse(next_href).query)).to eq(
      'q' => ['Item'], 'in' => ['name'], 'types[]' => ['model'], 'group' => ['namespace'], 'page' => ['2']
    )
  end

  it 'renders service unavailable rather than a zero-match state when the index is missing' do
    WoodsMap.configuration.index_dir = '/nonexistent/woods-index'
    get '/woods/search', params: { q: 'user', in: 'name' }

    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include('Nothing matches')
  end

  it 'renders service unavailable rather than a zero-match state when the index is unreadable' do
    allow(WoodsMap::Repository).to receive(:open).and_raise(WoodsMap::Repository::UnreadableIndex, 'corrupt')
    get '/woods/search', params: { q: 'user', in: 'name' }

    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).not_to include('Nothing matches')
  end
end
