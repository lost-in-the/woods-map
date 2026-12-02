# frozen_string_literal: true

RSpec.describe 'Landscape', type: :request do
  context 'with container attribution' do
    before do
      WoodsMap.configuration.index_dir = WoodsMap::LandscapeIndex.path
      WoodsMap.configuration.system_name = 'Blog'
    end

    it 'defaults /woods/landscape to Structure with the diagram above the fold and expandable group rows' do
      get '/woods/landscape'
      document = html_response_document
      expect(response).to have_http_status(:ok)
      expect(document.at_css('nav[aria-label="Landscape tabs"] [aria-current=page]').text.squish)
        .to start_with('Structure')
      expect(document.at_css('.dia[data-controller~=diagram]')).not_to be_nil
      expect(document.css('table[aria-label="Code structure groups"] tbody tr:not(.sub) button.struct-group-btn'))
        .not_to be_empty
    end

    it 'draws the containers, the diagram and the relationships on the Containers tab' do
      get '/woods/landscape/containers'
      document = html_response_document
      expect(response).to have_http_status(:ok)
      expect(document.css('.c4box b').map { |b| b.text.strip }).to include(
        'Web process', 'Job runner', 'Primary database', 'Mail delivery'
      )
      expect(document.at_css('[data-controller~=diagram] pre').text).to start_with('flowchart LR')
      expect(document.at_css('table[aria-label=Relationships]')).not_to be_nil
    end

    it 'links each export to its plain-text URL' do
      get '/woods/landscape/containers'
      hrefs = html_response_document.css('a[data-export]').pluck('href')
      expect(hrefs).to eq(%w[/woods/landscape.mmd /woods/landscape.dsl /woods/landscape.c4])
    end

    it 'gives the container diagram one Mermaid copy, one .mmd link and one PR comment, the panel\'s own' do
      get '/woods/landscape/containers'
      tools = html_response_document.at_css('.dia .dh .tools')
      expect(tools.css('[data-controller="copy"]:not([data-pr-comment])').size).to eq(1)
      expect(tools.css('[data-pr-comment]').size).to eq(1)
      expect(tools.css('a[data-mermaid-url]').pluck('href')).to eq(['/woods/landscape.mmd'])
    end

    it 'serves the container diagram as Mermaid, Structurizr DSL and LikeC4 text' do
      { 'mmd' => 'flowchart LR', 'dsl' => 'workspace "Blog"', 'c4' => 'specification {' }.each do |ext, start|
        get "/woods/landscape.#{ext}"
        expect(response.media_type).to eq('text/plain')
        expect(response.body).to start_with(start).and end_with("\n")
        expect(response.headers['Content-Disposition']).to include("blog-containers.#{ext}")
      end
    end

    it 'lists the published domain clusters and opens the graph of each hub at depth 2' do
      get '/woods/landscape/domains'
      table = html_response_document.at_css('table[aria-label="Domain clusters"]')
      expect(table.text).to include('Users', 'User')
      expect(table.css('a').pluck('href')).to include(a_string_including('/woods/graph?centre=User', 'depth=2'))
      expect(table.css('a').pluck('href')).not_to include(a_string_including('group='))
    end

    it 'says in visible copy that the clusters are inferred, not declared ownership' do
      get '/woods/landscape/domains'
      intro = html_response_document.css('p.cap').find { |p| p.text.include?('Inferred relationship groups') }
      expect(intro.text).to include('Inferred relationship groups', 'not declared ownership')
    end

    it 'names the basis of each cluster beside it' do
      get '/woods/landscape/domains'
      row = html_response_document.at_css('table[aria-label="Domain clusters"] tbody tr')
      expect(row.css('td').map { |td| td.text.squish }).to include('namespace Users')
    end

    it 'gives the graph page one layout and no clusters layout (D-30)' do
      get '/woods/graph', params: { centre: 'User', type: 'model', group: 'clusters' }
      body = html_response_document.at_css('[data-controller~=graph]')
      expect(body.to_h.keys).not_to include('data-graph-clusters-value', 'data-graph-mode-value')
      expect(body.css('[data-layout]')).to be_empty
      expect(html_response_document.at_css('main.page-main')['data-layout']).to eq('workspace')
    end
  end

  context 'without container attribution' do
    it 'says what the containers need and still serves the hotspots' do
      get '/woods/landscape/containers'
      expect(html_response_document.at_css('.banner').text).to include('No container attribution')
      get '/woods/landscape/hotspots'
      expect(response).to have_http_status(:ok)
      expect(html_response_document.at_css('.facts.cols-3')).not_to be_nil
      expect(html_response_document.at_css('table[aria-label="Structural risk"]')).not_to be_nil
    end

    it 'names the first structural risks above the charts and jumps to the whole table' do
      get '/woods/landscape/hotspots'
      document = html_response_document
      findings = document.at_css('.named-findings')
      expect(findings.text.squish).to start_with('Named findings: uncovered hub UsersController, uncovered hub User')
      expect(findings.css('a').pluck('href')).to include('/woods/units/controller/UsersController', '#structural-risk')
      rows = document.css('table[aria-label="Structural risk"] tbody tr').size
      expect(findings.css('a').last.text).to eq("all #{rows} under Structural risk")
      expect(document.at_css('#structural-risk table[aria-label="Structural risk"]')).not_to be_nil
    end

    it 'answers 422 for the exports' do
      get '/woods/landscape.dsl'
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('no container attribution')
    end
  end
end
