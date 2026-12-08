# frozen_string_literal: true

require_relative 'support/browser_page'
require_relative 'support/hover_card_index'

# The unit workspace keeps its section tabs stuck under the bar while a deep
# page scrolls, without narrowing the source or covering a fragment target.
RSpec.describe 'The sticky workspace tab row in Chromium', type: :request do
  include WoodsMap::BrowserPage
  include HoverCardIndex

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  [1440, 960, 640, 390].each do |width|
    it "stays under the bar on a deep unit page without moving the source or covering a target at #{width}" do
      get '/woods/units/model/Caller'
      result = run_page(response.body, runner: context_runner, width: width, height: 500)
      expect(result).to include('tabsVisible' => true, 'tabsOneLine' => true, 'sourceWidth' => 'unchanged',
                                'targetClear' => true)
    end
  end

  def context_runner
    <<~JS
      const tabs = () => document.querySelector(".page-tabs")
      const src = document.querySelector(".cv .src")
      const row = document.querySelector(".cv .row")
      for (let i = 0; i < 300; i++) { const copy = row.cloneNode(true); copy.removeAttribute("id"); row.parentNode.append(copy) }
      const probe = document.createElement("section")
      probe.className = "sec"; probe.id = "probe-target"; probe.textContent = "target"
      document.querySelector(".main").append(probe)
      await settle()
      const before = [src.getBoundingClientRect().width, document.querySelector(".cv").getBoundingClientRect().width]
      window.scrollTo(0, 3000)
      await settle()
      const bar = document.querySelector("header.bar").getBoundingClientRect()
      const box = tabs().getBoundingClientRect()
      const after = [src.getBoundingClientRect().width, document.querySelector(".cv").getBoundingClientRect().width]
      location.hash = "#probe-target"
      await settle(100)
      const target = probe.getBoundingClientRect()
      report({
        tabsVisible: Math.abs(box.top - bar.bottom) < 1 && box.height > 0,
        tabsOneLine: box.height < 56,
        sourceWidth: JSON.stringify(before) === JSON.stringify(after) ? "unchanged" : [before, after],
        targetClear: target.top >= box.bottom - 0.5
      })
    JS
  end
end
