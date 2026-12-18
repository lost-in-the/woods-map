# frozen_string_literal: true

RSpec.describe WoodsMap::LandscapeExport do
  def export(&block)
    WoodsMap::Repository.open(WoodsMap::LandscapeIndex.path) do |repository|
      block.call(described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog "main"'), generation: 1))
    end
  end

  it 'draws the containers as a Mermaid flowchart with the system as a subgraph' do
    export do |e|
      expect(e.mermaid).to start_with("flowchart LR\n  subgraph system[\"Blog #quot;main#quot; · software system\"]")
      expect(e.mermaid).to include('db_primary[("', 'mail[["', 'web -->|"references [code_reference]"| db_primary',
                                   'web -->|"configured [solid_cache_store]"| cache',
                                   'jobs -->|"configured [smtp via Action Mailer]"| mail',
                                   'web -->|"configured [Active Storage]"| storage')
      expect(e.mermaid).not_to include('deliver_later', 'reads, writes', 'uploads [Active Storage]')
    end
  end

  it 'writes a Structurizr DSL workspace with one container view' do
    export do |e|
      expect(e.structurizr).to start_with(%(workspace "Blog 'main'" "Containers from a Woods index, gen 1" {))
      expect(e.structurizr).to include(
        %(db_primary = container "Primary database" "tables and the models over them" "postgresql" "Database"),
        %(web -> db_primary "references" "code_reference"),
        %(web -> cache "configured" "solid_cache_store"),
        %(jobs -> mail "configured" "smtp via Action Mailer"),
        %(web -> storage "configured" "Active Storage"), 'container system "Containers" {'
      )
      expect(e.structurizr).not_to include('deliver_later', 'reads, writes', '"delivers"', '"uploads"')
    end
  end

  it 'writes a LikeC4 model whose relationships name nested containers by path' do
    export do |e|
      expect(e.likec4).to include(
        "app = system 'Blog \"main\"' {",
        "app.web -> app.db_primary 'references' {\n    technology 'code_reference'\n  }",
        "app.web -> app.cache 'configured' {\n    technology 'solid_cache_store'\n  }",
        "app.jobs -> mail 'configured' {\n    technology 'smtp via Action Mailer'\n  }",
        "app.web -> storage 'configured' {\n    technology 'Active Storage'\n  }", 'view containers of app {'
      )
      expect(e.likec4).not_to include('deliver_later', "'reads, writes'", "'delivers'", "'uploads'")
      expect(e.filename('likec4')).to eq('blog-main-containers.c4')
    end
  end

  context 'with external services' do
    let(:service_graph) do
      {
        'nodes' => {
          'ChargesController' => { 'type' => 'controller', 'container' => 'web' }
        },
        'edges' => {
          'ChargesController' => [{ 'target' => 'Stripe', 'via' => 'service_call' }]
        }
      }
    end

    let(:service_gemfile) do
      {
        'metadata' => {
          'config_type' => 'gemfile',
          'external_services' => [
            { 'name' => 'Stripe', 'category' => 'payments', 'gems' => ['stripe'] },
            { 'name' => 'Sentry', 'category' => 'monitoring', 'gems' => ['sentry-ruby'] }
          ]
        }
      }
    end

    let(:service_export) do
      repository = instance_double(WoodsMap::Repository, graph: service_graph)
      allow(repository).to receive(:graph_node) do |id, type: nil|
        node = service_graph.dig('nodes', id)
        node && (type.nil? || node['type'].to_s == type.to_s) ? node : nil
      end
      allow(repository).to receive(:units).with(type: 'configuration').and_return([{ 'identifier' => 'Gemfile' }])
      allow(repository).to receive(:units).with(type: 'external_consumer').and_return([])
      allow(repository).to receive(:unit).with('Gemfile', type: 'configuration').and_return(service_gemfile)
      described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog'), generation: 1)
    end

    it 'labels indexed service calls and omits process arrows to declared-only services in Mermaid' do
      text = service_export.mermaid
      expect(text).to include('svc_sentry[[', 'web -->|"indexed calls [service_call]"| svc_stripe')
      expect(text).not_to include('web -->|"calls [client code]"| svc_stripe')
      expect(text).not_to match(/-->.*svc_sentry/)
    end

    it 'labels indexed service calls and omits process arrows to declared-only services in Structurizr DSL' do
      text = service_export.structurizr
      expect(text).to include('svc_sentry = softwareSystem "Sentry"',
                              'web -> svc_stripe "indexed calls" "service_call"')
      expect(text).not_to include('web -> svc_stripe "calls" "client code"')
      expect(text).not_to include('-> svc_sentry')
    end

    it 'labels indexed service calls and omits process arrows to declared-only services in LikeC4' do
      text = service_export.likec4
      expect(text).to include("svc_sentry = external 'Sentry'",
                              "app.web -> svc_stripe 'indexed calls' {\n    technology 'service_call'\n  }")
      expect(text).not_to include("app.web -> svc_stripe 'calls'")
      expect(text).not_to include('-> svc_sentry')
    end

    it 'appends valid static-evidence and per-service provenance comments to all three exports' do
      expected = [
        'Static index evidence, not observed execution.',
        'Service Sentry: client declared (Gemfile); no service_call edges.',
        'Service Stripe: indexed calls (1 unit; Gemfile and service_call edges).'
      ]
      expect(service_export.mermaid).to include(*expected.map { |line| "%% #{line}" })
      expect(service_export.structurizr).to include(*expected.map { |line| "// #{line}" })
      expect(service_export.likec4).to include(*expected.map { |line| "// #{line}" })
    end

    it 'keeps every physical export comment line prefixed when a service name contains CR or LF' do
      service_gemfile['metadata']['external_services'] << {
        'name' => "Bad\r\nINJECTED_LINE\nSECOND_LINE", 'category' => 'other', 'gems' => ['bad']
      }
      [['%% ', service_export.mermaid], ['// ', service_export.structurizr], ['// ', service_export.likec4]]
        .each do |prefix, output|
          lines = output.split(/\r\n|\r|\n/)
          tail = lines[lines.index("#{prefix}Static index evidence, not observed execution.")..]
          expect(tail).to all(start_with(prefix))
          expect(tail).not_to include('INJECTED_LINE', 'SECOND_LINE')
        end
    end
  end

  context 'with partial attribution and mailers without BehavioralProfile' do
    let(:single_attribution_warning) do
      'Partial container attribution: 1 applicable app unit unattributed. ' \
        'Relationship counts and arrows may also be incomplete.'
    end

    let(:partial_graph) do
      {
        'nodes' => {
          'UserMailer' => { 'type' => 'mailer', 'container' => 'jobs' },
          'OrdersController' => { 'type' => 'controller' }
        },
        'edges' => {}
      }
    end

    let(:partial_export) do
      repository = instance_double(WoodsMap::Repository, graph: partial_graph)
      allow(repository).to receive(:units).with(type: 'configuration').and_return([])
      allow(repository).to receive(:units).with(type: 'external_consumer').and_return([])
      described_class.new(WoodsMap::Landscape.new(repository, system_name: 'Blog'), generation: 1)
    end

    it 'omits invented mail delivery arrows and appends partial attribution comments in all three exports' do
      expect(partial_export.mermaid).to include(
        'Action Mailer (delivery method not established)',
        "%% #{single_attribution_warning}"
      ).and not_include('jobs -->', 'mail delivery configured')
      expect(partial_export.structurizr).to include(
        'Action Mailer (delivery method not established)',
        "// #{single_attribution_warning}"
      ).and not_include('jobs -> mail')
      expect(partial_export.likec4).to include(
        'Action Mailer (delivery method not established)',
        "// #{single_attribution_warning}"
      ).and not_include('app.jobs -> mail')
    end

    %w[mermaid structurizr likec4].each do |format|
      it "keeps plural attribution and incomplete relationships explicit in #{format}" do
        partial_graph['nodes']['OtherController'] = { 'type' => 'controller' }
        expect(partial_export.public_send(format)).to include(
          'Partial container attribution: 2 applicable app units unattributed. ' \
          'Relationship counts and arrows may also be incomplete.'
        )
      end
    end
  end
end
