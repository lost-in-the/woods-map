# frozen_string_literal: true

require_relative 'support/browser_page'

RSpec.describe 'The Units page rail type list in Chromium (woods-map#181)', type: :request do
  include WoodsMap::BrowserPage

  it 'stacks every type link on its own line with right-aligned counts at 1440px' do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

    get '/woods/units'
    report = run_page(response.body, runner: rail_runner, width: 1440)
    expect(report['count']).to be >= 2
    expect(report['sharedLine']).to eq([])
    expect(report['overflowing']).to eq([])
  end

  def rail_runner
    <<~JS
      const rail = document.querySelector("nav.rail")
      const railBox = rail.getBoundingClientRect()
      const links = [...rail.querySelectorAll(":scope > a.f")]
      const sharedLine = []
      const overflowing = []
      links.forEach((link, index) => {
        const box = link.getBoundingClientRect()
        if (box.right > railBox.right + 0.5 || link.scrollWidth > link.clientWidth + 1) {
          overflowing.push(link.textContent.trim())
        }
        if (index > 0) {
          const prev = links[index - 1].getBoundingClientRect()
          if (box.top < prev.bottom - 0.5) {
            sharedLine.push([links[index - 1].textContent.trim(), link.textContent.trim()])
          }
        }
      })
      report({ count: links.length, sharedLine, overflowing })
    JS
  end
end
