# frozen_string_literal: true

RSpec.describe 'Mermaid tools on the diagram panels', type: :request do
  def source_panel
    response.parsed_body.at_css('.dia pre.cmd').ancestors('.dia').first
  end

  it 'gives every diagram panel one copy tool and one .mmd link to the text it draws' do
    { 'schema' => '/woods/units/model/User/schema.mmd',
      'lifecycle?event=update' => '/woods/units/model/User/lifecycle.mmd?event=update',
      'graph?depth=2' => '/woods/units/model/User/graph.mmd?depth=2&direction=both' }.each do |tab, url|
      get "/woods/units/model/User/#{tab}"
      panel = source_panel
      tools = panel.at_css('.dh .tools')
      expect(tools.css('[data-controller="copy"]:not([data-pr-comment])').pluck('data-copy-text-value'))
        .to eq([panel.at_css('pre.cmd').text])
      link = tools.at_css('a[data-mermaid-url]')
      expect([link['href'], link['rel'], link['type']]).to eq([url, 'alternate', 'text/plain'])
    end
  end

  it 'links the passage and the impact paths, which carry Mermaid without a panel' do
    get '/woods/units/controller/UsersController/passage?action_name=edit'
    expect(response.parsed_body.at_css('header a[data-mermaid-url]')['href'])
      .to eq('/woods/units/controller/UsersController/passage.mmd?action_name=edit')
    get '/woods/impact?focus=User&depth=1&lens=changed'
    expect(response.parsed_body.at_css('header a[data-mermaid-url]')['href'])
      .to eq('/woods/impact.mmd?depth=1&focus=User')
  end

  it 'gives every panel exactly one Mermaid copy and one PR-comment copy' do
    %w[/woods/units/model/User/lifecycle /woods/erd /woods/units/model/User/schema].each do |path|
      get path
      bands = response.parsed_body.css('.dia .dh')
      count = ->(selector) { bands.map { |band| band.css(selector).size }.uniq }
      expect(count.call('[data-controller="copy"]:not([data-pr-comment])')).to eq([1]), path
      expect(count.call('[data-pr-comment][data-controller="copy"]')).to eq([1]), path
    end
  end

  it 'marks no generated type, the lanes included, as newer than GitHub\'s Mermaid; copying needs JavaScript' do
    get '/woods/units/model/User/schema'
    buttons = response.parsed_body.css('.dia .dh .tools button[data-controller]')
    expect(buttons.pluck('data-needs-js')).to all(eq('true'))
    expect(response.body).not_to include('may not render on GitHub')
    get '/woods/units/model/User/lifecycle', params: { view: 'lanes' }
    expect(response.body).to include('swimlane-beta')
    expect(response.body).not_to include('may not render on GitHub')
  end

  describe 'a diagram over its budget' do
    before { stub_const('WoodsMap::Neighbourhood::NODE_BUDGET', 2) }

    it 'keeps the copy and leaves out the .mmd link, which would answer 422' do
      get '/woods/units/model/User/graph'
      tools = response.parsed_body.css('.dia .dh .tools')
      expect([tools.css('[data-controller="copy"]').empty?, tools.css('a[data-mermaid-url]').size]).to eq([false, 0])
      expect(tools.text).to include('no .mmd over the budget')
      get '/woods/units/model/User/graph.mmd'
      expect(response).to have_http_status(:unprocessable_content)
    end

    it 'folds the Mermaid text under a disclosure instead of showing it' do
      get '/woods/units/model/User/graph'
      fold = response.parsed_body.at_css('.dia details.mmd-src')
      expect(fold.at_css('summary').text).to start_with('Mermaid text, ')
      expect(fold.at_css('pre.cmd').text).to start_with('flowchart LR')
    end
  end
end
