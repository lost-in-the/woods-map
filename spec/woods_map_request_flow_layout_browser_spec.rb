# frozen_string_literal: true

require_relative 'support/browser_page'

RSpec.describe 'Request flow page containment in Chromium', type: :request do
  include WoodsMap::BrowserPage

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  [320, 390, 640, 960, 1440].each do |width|
    { 'UsersController' => 'show', 'MicropostsController' => 'create' }.each do |controller, action|
      it "contains the body and source facts for #{controller}##{action} at #{width}px" do
        get "/woods/units/controller/#{controller}/passage", params: { action_name: action }
        expect(response).to have_http_status(:ok)
        result = run_page(response.body, width: width, runner: containment_runner)
        warn({ controller: controller, width: width, result: result }.to_json) if ENV['FLOW_LAYOUT_DIAGNOSTICS']
        expect([result.fetch('root'), result.fetch('body')]).to all(be <= width)
        expect(result.fetch_values('source_visible', 'facts_visible', 'source_focusable', 'matrix_accessible'))
          .to all(be(true))
      end
    end
  end

  def containment_runner
    <<~JS
      // Match the mounted headless viewport, without a classic scrollbar narrowing container queries.
      document.documentElement.style.scrollbarWidth = 'none'
      await settle()
      const geometry = {root: document.documentElement.scrollWidth, body: document.body.scrollWidth}
      const region = document.querySelector('.psg')
      const bounds = region.getBoundingClientRect()
      const inside = el => [...el.getClientRects()].every(box => box.left >= bounds.left && box.right <= bounds.right)
      const source = [...region.querySelectorAll('a')].find(a => a.textContent.includes('controllers/') && a.textContent.includes('.rb:'))
      source.focus({preventScroll: true})
      const matrix = document.querySelector('.tbl.matrix').closest('.tblwrap')
      const overflowing = matrix.scrollWidth > matrix.clientWidth
      matrix.focus()
      const matrixAccessible = !overflowing || (document.activeElement === matrix &&
        matrix.getAttribute('role') === 'region' && !!matrix.getAttribute('aria-label') &&
        getComputedStyle(matrix).overflowX === 'auto')
      if (overflowing) matrix.scrollLeft = matrix.scrollWidth
      const scrollable = !overflowing || matrix.scrollLeft > 0
      source.focus({preventScroll: true})
      report({...geometry,
        source_visible: shown(source) && inside(source),
        facts_visible: [...region.querySelectorAll('.iv')].every(el => shown(el) && inside(el)),
        source_focusable: document.activeElement === source && source.tabIndex === 0,
        matrix_accessible: matrixAccessible && scrollable})
    JS
  end
end
