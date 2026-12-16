# frozen_string_literal: true

require_relative 'support/browser_page'

RSpec.describe 'Mobile navigation and header chrome at 390px in Chromium', type: :request do
  include WoodsMap::BrowserPage

  it 'keeps Impact control labels paired, tabs sticky, and drops redundant table bottom borders' do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

    get '/woods/impact?focus=User&depth=2'
    report = run_page(response.body, runner: impact_mobile_runner, width: 390)
    expect(report).to eq('overflow' => false, 'orphanedLabels' => 0, 'tabsSticky' => true,
                         'wrappedSegs' => 0, 'doubleTableBorder' => false)
  end

  it 'keeps the Passage action segmented picker on one horizontal row at 390px without overflow' do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

    get '/woods/units/controller/UsersController/passage'
    report = run_page(response.body, runner: passage_mobile_runner, width: 390)
    expect(report).to eq('overflow' => false, 'orphanedLabels' => 0, 'wrappedSegs' => 0)
  end

  def impact_mobile_runner
    <<~JS
      const overflow = document.documentElement.scrollWidth > document.documentElement.clientWidth + 1
      let orphanedLabels = 0
      let wrappedSegs = 0
      for (const grp of document.querySelectorAll(".ctl-grp")) {
        const lbl = grp.querySelector(":scope > .lbl")
        const seg = grp.querySelector(":scope > .seg")
        if (lbl && seg) {
          const lr = lbl.getBoundingClientRect()
          const sr = seg.getBoundingClientRect()
          if (Math.abs((lr.top + lr.height / 2) - (sr.top + sr.height / 2)) > 8) orphanedLabels++
          const items = [...seg.children]
          if (items.length > 1 && Math.abs(items[0].getBoundingClientRect().top - items.at(-1).getBoundingClientRect().top) > 2) wrappedSegs++
        }
      }
      const tabs = document.querySelector(".page-main > .tabs.page-tabs")
      const firstSecTbl = document.querySelector(".main > .sec:has(+ .sec) > .tblwrap:last-child > .tbl")
      const doubleTableBorder = Boolean(firstSecTbl && parseFloat(getComputedStyle(firstSecTbl).borderBottomWidth) > 0)
      report({
        overflow,
        orphanedLabels,
        tabsSticky: Boolean(tabs && getComputedStyle(tabs).position === "sticky"),
        wrappedSegs,
        doubleTableBorder
      })
    JS
  end

  def passage_mobile_runner
    <<~JS
      const overflow = document.documentElement.scrollWidth > document.documentElement.clientWidth + 1
      let orphanedLabels = 0
      let wrappedSegs = 0
      for (const grp of document.querySelectorAll(".view-toolbar .ctl-grp")) {
        const lbl = grp.querySelector(":scope > .lbl")
        const seg = grp.querySelector(":scope > .seg")
        if (lbl && seg) {
          const lr = lbl.getBoundingClientRect()
          const sr = seg.getBoundingClientRect()
          if (Math.abs((lr.top + lr.height / 2) - (sr.top + sr.height / 2)) > 8) orphanedLabels++
          const items = [...seg.children]
          if (items.length > 1 && Math.abs(items[0].getBoundingClientRect().top - items.at(-1).getBoundingClientRect().top) > 2) wrappedSegs++
        }
      }
      report({ overflow, orphanedLabels, wrappedSegs })
    JS
  end
end
