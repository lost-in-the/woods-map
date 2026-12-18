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

  it 'gives wrapped Connections tile links an inline-block clickable box in map.css' do
    css = File.read(File.expand_path('../../app/assets/stylesheets/woods_map/map.css', __dir__))
    expect(css).to match(/\.wm \.facts dd a\{[^}]*display:inline-block/)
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

  context 'with a multi-chunk schema' do
    let(:erd) do
      WoodsMap::Repository.open(WoodsMap::LargeSchemaIndex.path) { |repo| WoodsMap::Erd.for(repo) }
    end

    before do
      WoodsMap::Erd.reset!
      WoodsMap.configuration.index_dir = WoodsMap::LargeSchemaIndex.path
    end

    after { WoodsMap::Erd.reset! }

    it 'keeps an explicit chunk without claiming focus on a table outside it' do
      table = 'accounts_model41s'
      chunk = erd.chunks('namespace').find { |candidate| candidate.tables.exclude?(table) }
      get "/woods/erd/#{chunk.number}", params: { focus: table }

      doc = response.parsed_body
      expect(response).to have_http_status(:ok)
      expect(doc.at_css('.dia[data-controller="diagram"] .dh b').text).to eq(chunk.label)
      expect(doc.css('table[aria-label="Tables in this group"] tbody tr[aria-current="true"]')).to be_empty
      expect(doc.css('.frame-facts .banner b').map(&:text)).not_to include("Focused on #{table}.")
    end
  end
end
