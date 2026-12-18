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

    %w[context containers].each do |tab|
      it "explains static evidence visibly on #{tab}" do
        get "/woods/landscape/#{tab}"
        document = html_response_document
        expect(response).to have_http_status(:ok)
        expect(document.css('.main p.cap').map { |paragraph| paragraph.text.squish })
          .to include('Static index evidence, not observed execution.')
      end

      it "exposes the named architecture columns as groups on #{tab} without people configured" do
        get "/woods/landscape/#{tab}"
        columns = html_response_document.css('.c4grid > .c4col')
        names = tab == 'context' ? ['The system', 'External systems'] : ['External systems']
        expect(columns.map { |column| [column['role'], column['aria-label']] })
          .to eq(names.map { |name| ['group', name] })
      end

      it "exposes configured People as a group on #{tab}" do
        WoodsMap.configuration.landscape_actors = [{ name: 'Author', description: 'Writes posts', uses: 'publishes' }]
        get "/woods/landscape/#{tab}"
        people = html_response_document.at_css('.c4grid > [aria-label="People"]')
        expect(people).not_to be_nil
        expect(people['role']).to eq('group')
        expect(people.css('.person b').map(&:text)).to eq(['Author'])
      end
    end

    it 'renders database references with recorded mechanisms instead of inferred Active Record activity' do
      get '/woods/landscape/containers'
      document = html_response_document
      rows = document.css('table[aria-label=Relationships] tbody tr')
      db_row = rows.find { |tr| tr.text.include?('Primary database') }
      expect(document.at_css('#ext-web').text).to include('Primary database, code_reference')
      expect(document.at_css('#ext-web').text).not_to include('Primary database, Active Record')
      expect(db_row.css('td').map { |td| td.text.squish }).to eq(
        ['Web process', 'code_reference', 'Primary database', '2 code_reference']
      )
      expect(document.at_css('[data-controller~=diagram] pre').text)
        .to include('web -->|"references [code_reference]"| db_primary')
    end

    it 'renders configured profile relationships explicitly on Runtime without inventing deliver_later' do
      get '/woods/landscape/containers'
      document = html_response_document
      rows = document.css('table[aria-label=Relationships] tbody tr').map do |tr|
        tr.css('td').map { |td| td.text.squish }
      end
      expect(document.at_css('#ext-jobs').text).to include('Mail delivery, configured (smtp via Action Mailer)')
      expect(document.at_css('#ext-jobs').text).not_to include('deliver_later')
      expect(rows).to include(
        ['Web process', 'configured (solid_cache_store)', 'Cache', 'BehavioralProfile'],
        ['Job runner', 'configured (smtp via Action Mailer)', 'Mail delivery', 'BehavioralProfile'],
        ['Web process', 'configured (Active Storage)', 'Object storage', 'BehavioralProfile']
      )
    end

    it 'shows visible evidence states on Runtime and Integrations without claiming absent inputs are unused' do
      get '/woods/landscape/containers'
      runtime_text = html_response_document.at_css('.main.landscape').text.squish
      get '/woods/landscape/context'
      context_text = html_response_document.at_css('.main.landscape').text.squish
      expect(runtime_text).to include('Optional: no people configured', 'not established')
      expect(context_text).to include('Optional: no user roles configured', 'not established')
      expect(context_text).not_to include('external services your code calls')
    end

    it 'qualifies unscoped Units links on Runtime boxes and Integrations app card while preserving attributed counts' do
      get '/woods/landscape/containers'
      web_counts = html_response_document.at_css('#ext-web .cnts').text.squish
      get '/woods/landscape/context'
      app_counts = html_response_document.at_css('div[aria-label="The system"] .cnts').text.squish
      expect(web_counts).to include('2 controllers', 'all units by type')
      expect(app_counts).to include('all units')
    end

    it 'labels Integrations export links explicitly as System context Mermaid vs Container exports' do
      get '/woods/landscape/context'
      links = html_response_document.css('span.goto a[rel=alternate]').map { |a| [a.text.squish, a['href']] }
      expect(links).to eq([
                            ['System context Mermaid', '/woods/landscape/context.mmd'],
                            ['Container Structurizr DSL', '/woods/landscape.dsl'],
                            ['Container LikeC4', '/woods/landscape.c4']
                          ])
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

  context 'with external services on Integrations' do
    def write_service_fixture(payload)
      dir = File.join(payload, 'configurations')
      gemfile = {
        'type' => 'configuration', 'identifier' => 'Gemfile', 'file_path' => 'Gemfile', 'namespace' => nil,
        'source_code' => '', 'dependencies' => [], 'dependents' => [], 'chunks' => [],
        'metadata' => {
          'config_type' => 'gemfile',
          'external_services' => [
            { 'name' => 'Stripe', 'category' => 'payments', 'gems' => ['stripe'] },
            { 'name' => 'Sentry', 'category' => 'monitoring', 'gems' => ['sentry-ruby'] }
          ]
        }
      }
      File.write(File.join(dir, "Gemfile_#{Digest::SHA256.hexdigest('Gemfile')[0, 8]}.json"), JSON.generate(gemfile))
      WoodsMap::LandscapeIndex.patch(File.join(dir, '_index.json')) do |entries|
        entries + [{ 'identifier' => 'Gemfile', 'file_path' => 'Gemfile', 'namespace' => nil,
                     'estimated_tokens' => 10, 'chunk_count' => 0 }]
      end
    end

    def patch_service_graph(payload)
      WoodsMap::LandscapeIndex.patch(File.join(payload, 'dependency_graph.json')) do |graph|
        graph['nodes']['Gemfile'] = { 'type' => 'configuration', 'file_path' => 'Gemfile', 'namespace' => nil }
        graph['type_index']['configuration'] << 'Gemfile' if graph['type_index']
        graph['edges']['UsersController'] << { 'target' => 'Stripe', 'via' => 'service_call' }
        graph['edges']['ApplicationJob'] << { 'target' => 'Amazon S3', 'via' => 'service_call' }
        graph
      end
    end

    def patch_service_manifest(payload)
      WoodsMap::LandscapeIndex.patch(File.join(payload, 'manifest.json')) do |manifest|
        manifest['counts'] = manifest['counts'].merge('configurations' => manifest['counts']['configurations'] + 1)
        manifest.merge('total_units' => manifest['total_units'] + 1)
      end
    end

    def context_relationship_rows(document)
      document.css('table[aria-label="Context relationships"] tbody tr').map do |tr|
        tr.css('td').map { |td| td.text.squish }
      end
    end

    let(:service_index_dir) { Dir.mktmpdir('woods-map-services') }

    before do
      FileUtils.cp_r(File.join(WoodsMap::LandscapeIndex.path, '.'), service_index_dir)
      payload = File.join(service_index_dir, 'payloads', 'gen-1')
      write_service_fixture(payload)
      patch_service_graph(payload)
      patch_service_manifest(payload)
      WoodsMap.configuration.index_dir = service_index_dir
      WoodsMap.configuration.system_name = 'Blog'
    end

    after do
      FileUtils.remove_entry(service_index_dir) if File.directory?(service_index_dir)
    end

    it 'renders declared-only and called service evidence in the app card and Context relationships table' do
      get '/woods/landscape/context'
      document = html_response_document
      app_card = document.at_css('div[aria-label="The system"]').text.squish
      expect(app_card).to include('Sentry, client declared', 'Amazon S3, indexed calls', 'Stripe, indexed calls')
      expect(app_card).not_to include('Sentry, calls')
      expect(context_relationship_rows(document)).to include(
        ['Blog', 'client declared', 'Sentry', 'Gemfile'],
        ['Blog', 'indexed calls', 'Amazon S3', 'service_call edges'],
        ['Blog', 'indexed calls', 'Stripe', 'Gemfile and service_call edges']
      )
    end

    it 'renders declared-only and indexed call labels in the Context Mermaid diagram' do
      get '/woods/landscape/context'
      mermaid = html_response_document.at_css('[data-controller~=diagram] pre').text
      expect(mermaid).to include('system -->|"client declared"| svc_sentry',
                                 'system -->|"indexed calls"| svc_amazon_s3',
                                 'system -->|"indexed calls"| svc_stripe')
      expect(mermaid).not_to include('system -->|"calls"| svc_sentry')
    end
  end

  context 'with partial container attribution' do
    let(:partial_index_dir) { Dir.mktmpdir('woods-map-partial') }
    let(:unattributed_identifiers) { %w[MicropostsController] }

    before do
      FileUtils.cp_r(File.join(WoodsMap::LandscapeIndex.path, '.'), partial_index_dir)
      graph_path = File.join(partial_index_dir, 'payloads', 'gen-1', 'dependency_graph.json')
      WoodsMap::LandscapeIndex.patch(graph_path) do |graph|
        unattributed_identifiers.each { |id| graph['nodes'].fetch(id).delete('container') }
        graph
      end
      WoodsMap.configuration.index_dir = partial_index_dir
      WoodsMap.configuration.system_name = 'Blog'
    end

    after do
      FileUtils.remove_entry(partial_index_dir) if File.directory?(partial_index_dir)
    end

    it 'visibly reports partial container attribution on Runtime' do
      get '/woods/landscape/containers'
      text = html_response_document.at_css('.main.landscape').text.squish
      expect(text).to include('Partial container attribution: no container is recorded for 1 applicable app unit.',
                              'Unattributed units are omitted from boxes and membership counts.',
                              'Relationship counts and arrows may also be incomplete.')
    end

    context 'with multiple unattributed units' do
      let(:unattributed_identifiers) { %w[MicropostsController UsersController] }

      it 'keeps the warning grammatical and qualifies relationships as well as membership' do
        get '/woods/landscape/containers'
        text = html_response_document.at_css('.main.landscape').text.squish
        expect(text).to include('Partial container attribution: no container is recorded for 2 applicable app units.',
                                'Unattributed units are omitted from boxes and membership counts.',
                                'Relationship counts and arrows may also be incomplete.')
      end
    end
  end

  context 'with shared units on Runtime' do
    let(:shared_index_dir) { Dir.mktmpdir('woods-map-shared') }

    before do
      FileUtils.cp_r(File.join(WoodsMap::LandscapeIndex.path, '.'), shared_index_dir)
      graph_path = File.join(shared_index_dir, 'payloads', 'gen-1', 'dependency_graph.json')
      WoodsMap::LandscapeIndex.patch(graph_path) do |graph|
        graph['nodes']['BillingService'] = { 'type' => 'service', 'container' => 'shared' }
        graph
      end
      WoodsMap.configuration.index_dir = shared_index_dir
      WoodsMap.configuration.system_name = 'Blog'
    end

    after do
      FileUtils.remove_entry(shared_index_dir) if File.directory?(shared_index_dir)
    end

    it 'qualifies shared-unit links to unfiltered Units' do
      get '/woods/landscape/containers'
      text = html_response_document.at_css('.c4sys p.cap').text.squish
      expect(text).to include('shared by every process:', '1 service', 'all units by type')
    end
  end
end
