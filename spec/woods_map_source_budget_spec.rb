# frozen_string_literal: true

require_relative 'support/browser_page'

# Source first (Pillar 4): line 1 of a unit's code stays near the top of the
# viewport with the collapsed inline facts strip and the build-mismatch chip
# showing, since the chip replaced the banner that once pushed the code down.
RSpec.describe 'The source-first budget in Chromium', type: :request do
  include WoodsMap::BrowserPage

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  [[1440, 240], [960, 280], [390, 340]].each do |width, budget|
    it "starts line 1 of the source within #{budget}px at #{width}, with the build mismatch chip" do
      comparison = Woods::BuildComparison.new(state: 'version_mismatch', message: 'Index written by 2.1.0.',
                                              writer_version: '2.1.0', reader_version: '2.2.0.alpha')
      allow(Woods::BuildIdentity).to receive(:compare).and_return(comparison)
      get '/woods/units/model/User'
      result = run_page(response.body, width: width, height: width < 640 ? 844 : 900, runner: <<~JS)
        report({ top: document.querySelector(".cv .row .src").getBoundingClientRect().top,
                 chip: !!document.querySelector("header.bar .bar-fresh.is-differs") })
      JS
      expect(result['chip']).to be(true)
      expect(result['top']).to be <= budget
    end
  end
end
