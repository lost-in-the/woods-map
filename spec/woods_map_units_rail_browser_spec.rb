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

  it 'links every sidebar type to a ?type= filter so clicking shows only that type' do
    get '/woods/units'
    doc = html_response_document
    type_links = doc.css('nav.rail > a.f').reject { |a| a['href'] == '/woods/units' }
    expect(type_links).not_to be_empty
    expect(type_links.map { |a| a.attr('href') }).to all(match(%r{\A/woods/units\?type=[^#]+\z}))

    first_href = type_links.first.attr('href')
    selected_type = URI.decode_www_form(URI(first_href).query).to_h['type']
    get first_href
    filtered = html_response_document
    expect(filtered.css('table.units-table tbody').map { |b| b.attr('id') }).to eq(["type-#{selected_type}"])
    expect(filtered.at_css("nav.rail > a.f[href='#{first_href}']")['aria-current']).to eq('page')
  end

  it 'sticks the Units table and section headers on desktop and keeps them static on mobile' do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

    get '/woods/units'
    desktop = run_page(response.body, runner: units_sticky_runner, width: 1440, height: 600)
    expect(desktop).to include('theadPosition' => 'sticky', 'groupPosition' => 'sticky',
                               'theadStuck' => true, 'groupBelowThead' => true)

    mobile = run_page(response.body, runner: units_sticky_runner, width: 390, height: 700)
    expect(mobile['groupPosition']).to eq('static')
  end

  def units_sticky_runner
    <<~JS
      const table = document.querySelector("table.units-table")
      const thead = table.querySelector("thead th")
      const group = table.querySelector("tr.grp-head th")
      const body = table.querySelector("tbody")
      const sample = body.querySelector("tr:not(.grp-head)")
      if (sample) {
        for (let i = 0; i < 40; i++) body.append(sample.cloneNode(true))
      }
      await settle(150)
      window.scrollTo(0, 500)
      await settle(150)
      const bar = document.querySelector("header.bar").getBoundingClientRect()
      const headRect = thead.getBoundingClientRect()
      const groupRect = group.getBoundingClientRect()
      report({
        theadPosition: getComputedStyle(thead).position,
        groupPosition: getComputedStyle(group).position,
        theadStuck: Math.abs(headRect.top - bar.bottom) < 2,
        groupBelowThead: groupRect.top >= headRect.bottom - 1 && groupRect.top <= headRect.bottom + 2
      })
    JS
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
