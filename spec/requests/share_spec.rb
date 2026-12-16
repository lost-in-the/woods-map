# frozen_string_literal: true

RSpec.describe 'The Share menu', type: :request do
  def doc
    response.parsed_body
  end

  def menu
    doc.at_css('.ident details.share[data-controller="share"]')
  end

  it 'sits in the unit controls before the primary action with the focus URL readable without a script' do
    get '/woods/units/model/User/lifecycle', params: { event: 'update' }
    copy = menu.at_css('[data-share-target="copyUrl"]')
    expect([menu.at_css('summary.btn').text, menu.at_css('.sh-url').text])
      .to eq(['Share ▾', "#{request.base_url}/woods/units/model/User/lifecycle?event=update"])
    expect([copy['data-copy-text-value'], copy.attributes.key?('data-needs-js')])
      .to eq([menu.at_css('.sh-url').text, true])
    expect(menu.xpath('following-sibling::*').first.text).to eq('Code at L1')
  end

  it 'offers the focus URL and no Markdown or JSON report on unit and impact pages (D-25)' do
    get '/woods/units/model/User'
    expect(menu.text).not_to include('Markdown', 'JSON')
    get '/woods/impact', params: { focus: 'User' }
    expect([menu.at_css('.sh-url').text, menu.text.include?('Markdown')])
      .to eq(["#{request.base_url}/woods/impact?focus=User", false])
    get '/woods/impact', params: { mode: 'range' }
    expect(menu.text).not_to include('Markdown', 'JSON')
  end

  it 'leaves the Mermaid list to the page: an empty, hidden slot the script fills from the diagram panels' do
    get '/woods/units/model/User/schema'
    expect(menu.at_css('[data-share-target="diagrams"]')['hidden']).not_to be_nil
    expect(doc.css('.dia [data-diagram-target="source"]').size).to be_positive
  end

  it 'says what the link carries and what it does not, without freezing a generation or hop count' do
    get '/woods/units/model/User/schema'
    note = menu.at_css('.sh-carries')
    expect(note.text).to include('carries this page and its query', 'entry and pins')
    expect(note.text).to include('does not carry notes, a conclusion or questions')
    expect(note.text).to include('browser Back state', 'not a frozen copy')
  end

  it 'strips private and return query parameters from the shared focus URL' do
    get '/woods/units/model/User/lifecycle', params: {
      event: 'update', token: 'never-shared', return_to: '/private/back', back: '/prev', note: 'local-only'
    }

    url = menu.at_css('.sh-url').text
    expect(url).to eq("#{request.base_url}/woods/units/model/User/lifecycle?event=update")
    expect(menu.at_css('[data-share-target="copyUrl"]')['data-copy-text-value']).to eq(url)
    expect(menu.at_css('.sh-stripped').text).to include('Omitted 4 non-shareable query parameters')
  end

  it 'previews the exact shared scope, pinned snapshot, explicit exclusions, and hidden line-anchor slot' do
    get '/woods/units/model/User/lifecycle', params: { event: 'update' }

    preview = menu.at_css('.sh-preview')
    expect(preview.at_css('[data-share-target="scope"]').text).to include('event=update')
    expect(preview.at_css('[data-share-target="snapshot"]').text).to include('gen 1', 'current snapshot')
    expect(preview.text).to include('Private local notes', 'browser Back state', 'auth tokens', 'return parameters')
    expect(preview.at_css('[data-share-target="anchor"]')['hidden']).not_to be_nil
  end

  it 'explains retained-vs-current semantics on Trail without touching the separate handoff summary opt-in' do
    get '/woods/trail', params: {
      entry: 'UsersController#show', pin: ['model:User'], gen: '1', hops: '2', return_to: '/secret'
    }

    expect(menu.at_css('.sh-url').text).to include('entry=UsersController%23show', 'gen=1', 'hops=2')
    expect(menu.at_css('.sh-url').text).not_to include('return_to', 'secret')
    expect(menu.at_css('[data-share-target="snapshot"]').text).to include('requests gen 1 when retained')
    expect([menu.text.include?('Markdown'), doc.at_css('[data-action="pinboard#copySummary"]').present?])
      .to eq([false, true])
  end

  it 'reports unretained Trail generation fallback to the current snapshot' do
    get '/woods/trail', params: { entry: 'UsersController#show', pin: ['model:User'], gen: '99' }

    expect(menu.at_css('[data-share-target="snapshot"]').text)
      .to include('Requested gen 99 is not retained', 'Viewing current gen 1')
  end

  it 'explains gen on unit History as a commit filter while stripping ignored gen on unit Schema' do
    get '/woods/units/model/User/history', params: { gen: '1' }
    expect(menu.at_css('.sh-url').text).to end_with('/woods/units/model/User/history?gen=1')
    expect(menu.at_css('[data-share-target="snapshot"]').text)
      .to include('filters commits', 'does not switch snapshots')

    get '/woods/units/model/User/schema', params: { gen: '1' }
    expect(menu.at_css('.sh-url').text).to end_with('/woods/units/model/User/schema')
    expect(menu.at_css('[data-share-target="snapshot"]').text).not_to include('when retained')
  end

  it 'preserves the mediated-warning scope without including private notes' do
    get '/woods/impact', params: { focus: 'User', lens: 'risks', mediated: 'hide', note: 'private-only' }

    url = menu.at_css('.sh-url').text
    expect(url).to include('mediated=hide', 'lens=risks')
    expect(url).not_to include('private-only', 'note=')
  end

  it 'preserves Impact range pagination parameters cpage and apage while stripping private params' do
    get '/woods/impact', params: { from: 'gen:1', to: 'now', lens: 'changed', cpage: '2', apage: '3', return_to: '/x' }

    url = menu.at_css('.sh-url').text
    expect(url).to include('cpage=2', 'apage=3', 'lens=changed')
    expect(url).not_to include('return_to')
  end

  it 'renders an explicit accessible Close button inside the Share panel for touch dismissal' do
    get '/woods/units/model/User/schema'

    close = menu.at_css('.share-panel .sh-head button.sh-close')
    expect([close&.text&.strip, close&.[]('type'), close&.[]('aria-label')]).to eq(
      ['Close', 'button', 'Close share menu']
    )
    expect([close['data-action'], close.attributes.key?('data-needs-js')]).to eq(['share#close', true])
  end
end
