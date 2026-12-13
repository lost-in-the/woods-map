# frozen_string_literal: true

require_relative '../support/large_schema_index'

RSpec.describe 'Edge tile overflow disclosures and ERD focus (woods-map#180, #182)', type: :request do
  let(:helper) do
    Class.new do
      include ActionView::Helpers::TagHelper
      include ActionView::Helpers::UrlHelper
      include ActionView::Context
      include WoodsMap::UnitsHelper

      def unit_link(identifier, type, label: nil)
        tag.a(label || identifier, href: "/woods/units/#{type}/#{identifier}")
      end
    end.new
  end

  it 'renders overflow links inside an interactive disclosure instead of dead "+N more" text' do
    html = helper.tile_links([%w[One model], %w[Two model], %w[Three model], %w[Four model], %w[Five service]])
    doc = Nokogiri::HTML::DocumentFragment.parse(html)

    expect(doc.at_css('details.tile-more > summary.tile-more-toggle').text).to eq('+2 more')
    expect(doc.css('details.tile-more .tile-more-list a').pluck('href'))
      .to eq(['/woods/units/model/Four', '/woods/units/service/Five'])
  end

  it 'selects and highlights the requested table on /woods/erd?focus=' do
    WoodsMap::Erd.reset!
    get '/woods/erd', params: { focus: 'users' }

    focused = response.parsed_body.at_css('table[aria-label="Tables in this group"] tbody tr[aria-current="true"]')
    expect(response).to have_http_status(:ok)
    expect(focused&.[]('id')).to eq('table-users')
  end

  it 'links the model Schema tab to /woods/erd focused on that table' do
    get '/woods/units/model/User/schema'
    erd_link = response.parsed_body.at_css('section[aria-label="Entity relationship"] p.cap a')

    expect(response).to have_http_status(:ok)
    expect(erd_link['href']).to include('/woods/erd?focus=users')
  end

  it 'paginates whole-database ERD schema findings so large schemas stay bounded' do
    WoodsMap::Erd.reset!
    stub_const('WoodsMap::ErdController::FINDINGS_PER_PAGE', 1)
    get '/woods/erd'

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css('table[aria-label="Schema findings"] tbody tr').size).to eq(1)
    expect(response.parsed_body.at_css('nav.pager')).not_to be_nil
  end

  context 'with a multi-chunk schema (#200)' do
    before do
      WoodsMap::Erd.reset!
      WoodsMap.configuration.index_dir = WoodsMap::LargeSchemaIndex.path
    end

    after { WoodsMap::Erd.reset! }

    it 'focuses the table that actually lives in the other chunk on /woods/erd cross-group links' do
      get '/woods/erd', params: { chunk: 1 }
      rows = response.parsed_body.css('table[aria-label="Links to other groups"] tbody tr')
      incoming = rows.find { |tr| tr.css('td')[1].text.strip == 'accounts_model1s' }
      from_table = incoming.css('td')[0].at_css('a').text.strip
      expect(incoming.css('td')[1].at_css('a')['href']).not_to include('chunk=')
      expect(incoming.css('td')[3].at_css('a')['href']).to include("focus=#{from_table}")
    end
  end

  it 'omits the Class diagram and false orphan FKs on database_table schema pages (#200)' do
    get '/woods/units/database_table/table:microposts/schema'
    doc = response.parsed_body
    expect(doc.at_css('section[aria-label="Class diagram"]')).to be_nil
    facts_row = doc.css('table[aria-label="Database facts"] tbody tr')
                   .find { |tr| tr.text.include?('FK without association') }
    expect(facts_row.text).not_to include('user_id')
  end

  it 'renders one visible Export menu with .mmd download in the graph fallback without JS' do
    get '/woods/units/model/User/graph'
    doc = response.parsed_body

    expect(response).to have_http_status(:ok)
    expect(doc.css('details.dia-export').size).to eq(1)
    expect(doc.css('[data-graph-target="panel"][hidden] details.dia-export').size).to eq(0)
    expect(doc.at_css('#graph-flowchart details.dia-export a[data-mermaid-url][download]')).not_to be_nil
  end

  it 'renders one visible Export menu with .mmd download in the pinned Trail graph fallback without JS' do
    get '/woods/trail', params: { pin: %w[model:User model:Micropost] }
    host = response.parsed_body.at_css('section[aria-labelledby="trail-graph"]')

    expect(response).to have_http_status(:ok)
    expect(host.css('details.dia-export').size).to eq(1)
    expect(host.css('[data-graph-target="panel"][hidden] details.dia-export').size).to eq(0)
    expect(host.at_css('#trail-graph-flowchart details.dia-export a[data-mermaid-url][download]')).not_to be_nil
  end
end
