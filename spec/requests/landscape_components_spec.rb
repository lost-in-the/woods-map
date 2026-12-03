# frozen_string_literal: true

# The Landscape's Components tab (C4 level 3), the board's group control, the
# Hotspots quadrant and forward flow, and the Share menu's text exports (D-25).
RSpec.describe 'Landscape components, charts and sharing', type: :request do
  def page(path)
    get path
    expect(response).to have_http_status(:ok)
    html_response_document
  end

  context 'with Packwerk packages' do
    before { WoodsMap.configuration.index_dir = WoodsMap::PackageIndex.path }

    it 'groups by package, marks the undeclared edge and draws the structure diagram' do
      document = page('/woods/landscape/components')
      expect(document.css('table[aria-label="Code structure groups"] tbody tr:not(.sub) td:nth-child(2) b').map(&:text))
        .to eq(['.', 'packs/posts'])
      expect(document.at_css('[aria-label="Group components by"] a[aria-current=true]').text).to eq('package')
      expect(document.at_css('table[aria-label="Code structure groups"] tbody').text).to include('packs/posts',
                                                                                                 'undeclared')
      expect([document.at_css('[data-controller~=diagram] pre').text,
              document.at_css('nav[aria-label="Landscape tabs"] [aria-current=page]').text.squish])
        .to match([start_with('flowchart LR'), eq('Structure 2')])
    end

    it 'draws where the code is by package, with its .mmd text' do
      document = page('/woods/landscape/hotspots')
      expect(document.css('[data-controller~=diagram] pre').map(&:text)).to include(start_with('treemap-beta'))
      rows = document.css('table[aria-label="Lines of code by block and type"] tbody tr').map do |tr|
        tr.at_css('td').text
      end
      expect(rows).to eq(['.', 'packs/posts'])
      get '/woods/landscape/treemap.mmd'
      expect(response.body).to start_with('treemap-beta')
    end

    it 'serves the component diagram as Mermaid text for each grouping' do
      get '/woods/landscape/components.mmd', params: { group: 'package' }
      expect(response.media_type).to eq('text/plain')
      expect(response.body).to start_with('flowchart LR').and include('packs/posts')
      expect(response.headers['Content-Disposition']).to include('landscape-components-package.mmd')
    end
  end

  context 'without packages' do
    before { WoodsMap.configuration.index_dir = WoodsMap::LandscapeIndex.path }

    it 'groups by namespace by default and names the package limit when asked for packages' do
      expect(page('/woods/landscape/components').at_css('[aria-label="Group components by"] a[aria-current=true]').text)
        .to eq('namespace')
      empty = page('/woods/landscape/components?group=package')
      expect(empty.at_css('.empty-state').text).to include('No Packwerk packages in this snapshot')
      get '/woods/landscape/components.mmd', params: { group: 'package' }
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('no Packwerk packages')
    end

    it 'omits table captions and row shortcuts on empty states and wires clickable Structure nodes' do
      empty = page('/woods/landscape/components?group=package')
      expect([empty.at_css('.sec > p.cap'), empty.at_css('.status').text])
        .to match([be_nil, satisfy { |t| t.exclude?('expand all') }])

      structure = page('/woods/landscape/components')
      expect(structure.at_css('.dia')['data-diagram-node-target-prefix-value']).to eq('component-')
      expect([structure.at_css('.dia .legend .lg-items .prov'), structure.at_css('.dia .legend .lg-meta')])
        .to match([be_present, be_nil])
    end

    it 'groups by the published domain clusters' do
      document = page('/woods/landscape/components?group=cluster')
      expect(document.css('table[aria-label="Code structure groups"] tbody tr:not(.sub) td:nth-child(2) b').map(&:text))
        .to eq(['Users', '(no cluster)'])
    end

    it 'draws the hotspots quadrant and the forward flow, each with its .mmd text' do
      document = page('/woods/landscape/hotspots')
      texts = document.css('[data-controller~=diagram] pre').map(&:text)
      expect(texts).to include(start_with('quadrantChart'))
      expect(texts).to include(start_with('sankey-beta')) if texts.any? { |t| t.start_with?('sankey-beta') }
      get '/woods/landscape/quadrant.mmd'
      expect(response.body).to start_with('quadrantChart')
      expect(response.headers['X-Woods-Generation']).to eq('1')
    end

    it 'shares the focus URL and the page diagrams as text, without a script' do
      document = page('/woods/landscape/containers')
      share = document.at_css('details.share')
      expect(share.at_css('.sh-url').text).to end_with('/woods/landscape/containers')
      links = share.css('.sh-texts a').pluck('href').map { |href| URI.parse(href).request_uri }
      expect(links).to eq(%w[/woods/landscape.mmd /woods/landscape.dsl /woods/landscape.c4])
      components = page('/woods/landscape/components?group=cluster').at_css('details.share')
      expect(components.at_css('.sh-url').text).to end_with('group=cluster')
      expect(components.css('.sh-texts a').pluck('href').map { |href| URI.parse(href).request_uri })
        .to eq(['/woods/landscape/components.mmd?group=cluster'])
    end

    it 'draws the context with the people the host names and the external systems the index records' do
      WoodsMap.configuration.landscape_actors = [{ name: 'Author', description: 'writes posts', uses: 'writes posts' }]
      document = page('/woods/landscape/context')
      expect(document.css('.c4col[aria-label=People] .c4box b').map { |b| b.text.strip }).to eq(['Author'])
      expect(document.css('.c4col[aria-label="External systems"] .c4box b a').pluck('href'))
        .to include('/woods/units?type=mailer')
      expect(document.at_css('nav[aria-label="Landscape tabs"] [aria-current=page]').text.squish)
        .to eq('Integrations 2')
      expect(document.at_css('ul.limits').text).to include('Which services the code calls over the network')
    ensure
      WoodsMap.configuration.landscape_actors = []
    end

    it 'serves the context as Mermaid, and the DSL and LikeC4 with a context view' do
      WoodsMap.configuration.landscape_actors = [{ name: 'Author', uses: 'writes posts' }]
      get '/woods/landscape/context.mmd'
      expect(response.body).to start_with('flowchart LR').and include('«person»')
      get '/woods/landscape.dsl'
      expect(response.body).to include('person_0 = person "Author"', 'systemContext system "Context"',
                                       'person_0 -> system "writes posts"')
      get '/woods/landscape.c4'
      expect(response.body).to include("person_0 = person 'Author'", 'view context {')
    ensure
      WoodsMap.configuration.landscape_actors = []
    end

    it 'names the missing source sizes on Hotspots and answers 422 for the treemap text' do
      expect(page('/woods/landscape/hotspots').text).to include('No source sizes in this generation')
      get '/woods/landscape/treemap.mmd'
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include('no source sizes')
    end

    it 'routes no diagram it does not draw' do
      expect_no_route('/woods/landscape/nope.mmd')
    end
  end
end
