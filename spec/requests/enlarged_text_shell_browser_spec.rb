# frozen_string_literal: true

require_relative '../support/browser_page'

RSpec.describe 'Enlarged text shell layout', type: :request do
  include WoodsMap::BrowserPage

  let(:measure_text_sizes) do
    <<~JS
      const sizes = ["md", "lg", "xl"]
      const measure = () => {
        const shell = document.querySelector(".app-shell")
        const rail = document.querySelector(".activity-rail")
        const main = document.querySelector(".page-main")
        const ident = document.querySelector(".ident")
        const title = document.querySelector(".ident .t1")
        const ctl = document.querySelector(".ident .ctl")
        return {
          textAttr: document.body.dataset.text || "md",
          availableWidth: document.documentElement.clientWidth,
          railShown: shown(rail),
          railWidth: rail ? Math.round(rail.getBoundingClientRect().width) : 0,
          gridColumns: getComputedStyle(shell).gridTemplateColumns,
          pageMainWidth: Math.round(main.getBoundingClientRect().width),
          identWidth: Math.round(ident.getBoundingClientRect().width),
          titleWidth: Math.round(title.getBoundingClientRect().width),
          ctlWidth: Math.round(ctl.getBoundingClientRect().width)
        }
      }
      const results = {}
      for (const size of sizes) {
        const radio = document.querySelector(`#wm-display input[name="text"][value="${size}"]`)
        if (!radio) throw new Error(`Missing Display text radio for ${size}`)
        radio.checked = true
        radio.dispatchEvent(new Event("change", { bubbles: true }))
        await new Promise((resolve) => requestAnimationFrame(() => requestAnimationFrame(resolve)))
        results[size] = measure()
      }
      report(results)
    JS
  end

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  def impact_shell_metrics(width:)
    get '/woods/impact', params: { focus: 'User', depth: 2 }
    expect(response).to have_http_status(:ok)
    run_page(response.body, runner: measure_text_sizes, width: width, height: 900)
  end

  [320, 390].each do |width|
    context "when the viewport is #{width}px wide" do
      it 'keeps .page-main and header geometry full-width at md, lg, and xl text sizes' do
        metrics = impact_shell_metrics(width: width)
        %w[md lg xl].each do |size|
          available = metrics[size].fetch('availableWidth')
          expect(available).to be_between(width - 20, width)
          expect(metrics[size]).to include(
            'textAttr' => size, 'railShown' => false, 'gridColumns' => "#{available}px",
            'pageMainWidth' => available, 'identWidth' => available,
            'titleWidth' => be > 120, 'ctlWidth' => be >= available - 40
          )
        end
      end
    end
  end

  context 'when the viewport is 1440px wide' do
    it 'preserves the 72px rail at md and the 80px enlarged rail at lg and xl' do
      metrics = impact_shell_metrics(width: 1440)
      available = metrics['md'].fetch('availableWidth')
      expect(available).to be_between(1420, 1440)
      expect(metrics['md']).to include(
        'textAttr' => 'md', 'railShown' => true, 'railWidth' => 72, 'pageMainWidth' => available - 72
      )
      %w[lg xl].each do |size|
        expect(metrics[size]).to include(
          'textAttr' => size, 'railShown' => true, 'railWidth' => 80,
          'pageMainWidth' => metrics[size].fetch('availableWidth') - 80
        )
      end
    end
  end
end
