# frozen_string_literal: true

require_relative '../support/browser_page'

RSpec.describe 'Explanation focus clearance', type: :request do
  include WoodsMap::BrowserPage

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  [320, 390, 640, 1440].each do |width|
    %w[containers context].each do |page|
      it "keeps end-aligned focused explanations above mobile navigation on #{page} at #{width}px" do
        get "/woods/landscape/#{page}"
        result = run_page(response.body, width: width, runner: focus_clearance_runner)
        expect(result.fetch('count')).to be_positive
        expect(result.fetch('clear')).to be(true), result.inspect
        expect(result.fetch('bodyWidth')).to be <= width
      end
    end
  end

  def focus_clearance_runner
    <<~JS
      const buttons = [...document.querySelectorAll('button.info')]
      const checks = []
      for (const button of buttons) {
        button.scrollIntoView({block: 'end'})
        button.focus({preventScroll: true})
        await settle()
        const r = button.getBoundingClientRect()
        const hit = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
        // Native scrolling rounds offsets; tolerate subpixel residue, never a covering overlay.
        checks.push({clear: r.top >= -0.5 && r.bottom <= innerHeight + 0.5 && !!hit && button.contains(hit),
          top: r.top, bottom: r.bottom, hit: hit?.outerHTML.slice(0, 250)})
      }
      report({count: buttons.length, clear: checks.every(check => check.clear), checks, bodyWidth: document.body.scrollWidth})
    JS
  end
end
