# frozen_string_literal: true

RSpec.describe 'Schema navigation between published typed units', type: :request do
  let(:repository_changes) { [] }

  def named_link(text)
    html_response_document.css('a').find { |link| link.text.squish == text }
  end

  # Alter only this request's repository; controller, templates and original reads stay real.
  def change_repository(&change)
    repository_changes << change
    allow(WoodsMap::Repository).to receive(:new).and_wrap_original do |original, *args, **keywords|
      original.call(*args, **keywords).tap do |repository|
        repository_changes.each { |adapt| adapt.call(repository) }
      end
    end
  end

  def change_records(&change)
    change_repository do |repository|
      allow(repository).to receive(:read_unit_uncached).and_wrap_original do |original, id, type: nil|
        change.call(original.call(id, type: type)&.deep_dup, id, type)
      end
    end
  end

  def change_listing(&change)
    change_repository do |repository|
      allow(repository).to receive(:units).and_wrap_original do |original, type: nil|
        change.call(original.call(type: type).deep_dup, type)
      end
    end
  end

  def publish_qualified_users_table
    change_listing do |entries, type|
      if type == 'database_table'
        entries.each { |entry| entry['identifier'] = 'table:primary.users' if entry['identifier'] == 'table:users' }
      end
      entries
    end
    change_repository do |repository|
      allow(repository).to receive(:read_unit_uncached).and_wrap_original do |original, id, type: nil|
        if id == 'table:primary.users'
          original.call('table:users', type: type).deep_dup.merge('identifier' => id)
        else
          original.call(id, type: type)
        end
      end
    end
  end

  def visit_schema(path, **params)
    get path, params: params
    expect(response).to have_http_status(:ok)
  end

  it 'does not invent a table counterpart when the table record is missing' do
    change_records { |unit, id, _type| id == 'table:users' ? nil : unit }
    get '/woods/units/model/User/schema'
    expect(named_link('Table Schema · users')).to be_nil
    expect(html_response_document.text).to include('Table Schema unavailable: table not indexed.')
  end

  it 'does not pick a duplicate published table identity' do
    change_listing do |entries, type|
      if type == 'database_table'
        entries + entries.select do |e|
          e['identifier'] == 'table:users'
        end
      else
        entries
      end
    end
    get '/woods/units/model/User/schema'
    expect(named_link('Table Schema · users')).to be_nil
    expect(html_response_document.text).to include('database or table identity is ambiguous')
  end

  it 'does not guess the database for a model with a same-name table in another database' do
    change_records do |unit, id, _type|
      unit['metadata'].delete('database') if id == 'User'
      unit['metadata']['database'] = 'archive' if id == 'table:relationships'
      unit
    end
    get '/woods/units/model/User/schema'
    expect(named_link('Table Schema · users')).to be_nil
    expect(html_response_document.text).to include('database or table identity is ambiguous')
  end

  it 'uses the actual published table identifier rather than constructing one from the table name' do
    publish_qualified_users_table
    visit_schema '/woods/units/model/User/schema'
    link = named_link('Table Schema · users')
    expect(link['href']).to include('/database_table/table:primary.users/schema')
    visit_schema link['href']
    expect(named_link('Back to User Schema')).to be_present
  end

  it 'leaves a missing association target as text rather than opening Code or guessing a model' do
    change_records { |unit, id, type| id == 'Micropost' && type == 'model' ? nil : unit }
    get '/woods/units/model/User/schema'
    row = html_response_document.at_css('#association-microposts')
    expect(row.text).to include('Micropost (Schema identity unavailable)')
    expect(row.css('a')).to be_empty
  end

  it 'leaves an ambiguous typed model target as text' do
    change_listing do |entries, type|
      if type == 'model'
        entries + entries.select do |e|
          e['identifier'] == 'Micropost'
        end
      else
        entries
      end
    end
    get '/woods/units/model/User/schema'
    expect(html_response_document.at_css('#association-microposts').css('a')).to be_empty
  end

  it 'keeps associations projected from a table owning model navigable and returns to that table row' do
    get '/woods/units/database_table/table:users/schema'
    expect(html_response_document.at_css('#association-microposts').text.squish)
      .to include('✓ FK microposts.user_id → users')
    link = named_link('Micropost Schema')
    get link['href']
    back = named_link('Back to table:users · microposts')
    expect(back['href']).to include('/database_table/table:users/schema')
    get back['href']
    expect(response).to have_http_status(:ok)
    expect(html_response_document.at_css('#association-microposts')).to be_present
  end

  it 'does not call a table foreign key orphaned when a projected association names it' do
    get '/woods/units/database_table/table:microposts/schema'
    doc = html_response_document
    rows = doc.css('table[aria-label="Database facts"] tbody tr')
    row = rows.find { |tr| tr.css('td').first.text == 'FK without association' }
    expect(doc.at_css('#association-user').text.squish).to include('microposts.user_id')
    expect(row.css('td')[1].text.strip).to eq('none')
  end

  it 'does not treat arbitrary URLs or unrelated typed identities as return paths' do
    get '/woods/units/model/Micropost/schema', params: { origin_type: 'model', origin_identifier: 'User',
                                                         origin_association: 'missing',
                                                         return_to: 'https://example.com/' }
    expect(html_response_document.css('a').any? { |a| a.text.start_with?('Back to') }).to be(false)
    expect(html_response_document.css('a').any? { |a| a['href'].to_s.start_with?('https://example.com') }).to be(false)
  end

  it 'rejects an origin association that points at a different model' do
    get '/woods/units/model/Micropost/schema', params: { origin_type: 'model', origin_identifier: 'User',
                                                         origin_association: 'active_relationships' }
    expect(html_response_document.css('a').any? { |a| a.text.start_with?('Back to') }).to be(false)
  end

  it 'opens a related model Schema and returns to the originating association row' do
    visit_schema '/woods/units/model/User/schema'
    row = html_response_document.at_css('#association-microposts')
    link = row.css('a').find { |entry| entry.text == 'Micropost Schema' }
    expect(link['href']).to start_with('/woods/units/model/Micropost/schema')
    visit_schema link['href']
    back = named_link('Back to User · microposts')
    expect(back).to be_present
    expect(URI.parse(back['href']).fragment).to eq('association-microposts')
    visit_schema back['href']
    expect(html_response_document.at_css('#association-microposts').text).to include('has_many :microposts')
  end

  it 'keeps only supported grouping and column context through a related Schema round trip' do
    get '/woods/units/model/User/schema', params: { by: 'database', columns: 'all', layout: 'secret', return_to: 'https://example.com/' }
    link = named_link('Micropost Schema')
    expect(link['href']).to include('by=database', 'columns=all')
    expect(link['href']).not_to include('layout=', 'return_to=')
    get link['href']
    back = named_link('Back to User · microposts')
    expect(back['href']).to include('by=database', 'columns=all')
    get back['href']
    erd = html_response_document.css('a').find { |entry| entry['href'].to_s.include?('/erd?') }
    expect(erd['href']).to include('by=database', 'columns=all', 'focus=users')
  end

  it 'opens the published table Schema directly from the model Schema and returns locally' do
    visit_schema '/woods/units/model/User/schema'
    link = named_link('Table Schema · users')
    expect(link['href']).to start_with('/woods/units/database_table/table:users/schema')
    visit_schema link['href']
    expect(html_response_document.at_css('h1').text).to include('table:users')
    back = named_link('Back to User Schema')
    expect(back).to be_present
    visit_schema back['href']
    expect(html_response_document.at_css('h1').text).to include('User')
  end
end
