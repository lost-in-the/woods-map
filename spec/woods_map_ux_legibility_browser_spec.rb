# frozen_string_literal: true

require_relative 'support/browser_page'

RSpec.describe 'UX legibility and landing page in Chromium', type: :request do
  include WoodsMap::BrowserPage

  [1440, 960, 640, 390].each do |width|
    it "renders the /woods landing page with Inter UI text and zero horizontal overflow at #{width}px" do
      skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

      get '/woods'
      report = run_page(response.body, runner: landing_runner, width: width)
      expect(report).to include('overflow' => false, 'hasSearch' => true, 'hasTypes' => true)
      expect(report['bodyFont']).to include('Inter')
      expect(report['codeFont']).to include('Fira Code')
    end
  end

  def landing_runner
    <<~JS
      const wm = document.querySelector(".wm")
      const code = document.querySelector(".wm .cnt, .wm .sub")
      const overflow = document.documentElement.scrollWidth > document.documentElement.clientWidth + 1
      report({
        overflow,
        hasSearch: Boolean(document.querySelector(".home-search input[name='q']")),
        hasTypes: document.querySelectorAll(".home-types a").length > 0,
        bodyFont: getComputedStyle(wm).fontFamily,
        codeFont: code ? getComputedStyle(code).fontFamily : ""
      })
    JS
  end
end
