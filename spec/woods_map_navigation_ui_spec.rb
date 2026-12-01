# frozen_string_literal: true

require_relative 'support/browser_page'

# Navigation and keyboard details in Chromium, on pages the engine renders
# from the fixture index, with the shipped CSS and controllers: the files
# sheet (fetched on first open, folds, filter status, scroll), the activity
# rail at 900 and the phone bar and bottom nav at 390, the status bar, the trail, the peek, j / k, expand all,
# Shift+Slash, the passage's filter matrix and the timeline at 390.
RSpec.describe 'Navigation in Chromium', type: :request do
  include WoodsMap::BrowserPage

  let(:destinations) { %w[Home Units Landscape Graph Schema Impact History Trail] }

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

    WoodsMap::FileTree.reset!
  end

  def page_html(path, **params)
    get path, params: params
    expect(response).to have_http_status(:ok)
    response.body
  end

  def tree_fragment
    get '/woods/tree', params: { gen: 1 }
    response.body
  end

  it 'opens the files sheet from the bar at desktop width and loads the tree once, folded, with the current file' do
    html = page_html('/woods/units/model/User')
    runner = sheet_runner
    result = run_page(html, runner: runner, width: 1280, fetches: { '/woods/tree' => tree_fragment })
    expect(result).to include('toggle' => true, 'before' => 0, 'trees' => 1, 'foldedHideChildren' => true,
                              'current' => 'app/models/user.rb', 'currentShown' => true, 'restored' => true,
                              'cleared' => '')
    expect(result['none']).to start_with('No files match')
  end

  [1440, 960, 640, 390].each do |width|
    it "keeps one sheet opener, keyboard trapping and focus return at #{width}" do
      html = page_html('/woods/units/model/User')
      result = run_page(html, runner: sheet_focus_runner, width: width,
                              fetches: { '/woods/tree' => tree_fragment })
      expect(result).to include('openers' => 1, 'visible' => true, 'closeFocused' => true,
                                'trapped' => true, 'wrapped' => true, 'returned' => true, 'trees' => 1)
    end
  end

  it 'keeps the page sidebar on the page when opening Files at desktop width' do
    html = page_html('/woods/units')
    result = run_page(html, runner: desktop_files_only_runner, width: 1280,
                            fetches: { '/woods/tree' => tree_fragment })
    expect(result).to eq('sheetRails' => 0, 'pageRails' => 1, 'asideHidden' => true)
  end

  it 'keeps search, the primary nav, the status bar and the sheet header usable at 390' do
    html = page_html('/woods/units/model/User')
    runner = phone_runner
    result = run_page(html, runner: runner, width: 390, height: 740, fetches: { '/woods/tree' => tree_fragment })
    expect(result['search']).to include('tap' => true, 'slash' => true)
    expect(result.dig('search', 'width')).to be > 300
    expect(result).to include('clipped' => 0, 'toggle' => [44, 44], 'aa' => [44, 44], 'closeInView' => true,
                              'filterInView' => true, 'focus' => true, 'sheetNav' => 0)
    expect(result['nav']).to match_array(%w[Home Units Landscape Graph Schema Impact History Trail])
  end

  it 'keeps every destination in the activity rail at 900, and only files and sections in the sheet' do
    html = page_html('/woods/units/model/User')
    runner = tablet_runner
    result = run_page(html, runner: runner, width: 900, fetches: { '/woods/tree' => tree_fragment })
    expect(result).to eq('rail' => %w[Home Units Landscape Graph Schema Impact History Trail], 'current' => ['Units'],
                         'bottom' => 0, 'sheet' => 0)
  end

  it 'keeps one trail entry per title, never an empty one, and opens help on Shift+Slash' do
    html = page_html('/woods/units/model/User')
    runner = trail_runner
    expect(run_page(html, runner: runner)).to eq('links' => ['UsersController#index'], 'help' => true, 'keys' => 1)
  end

  it 'steps into the results with j from the page and toggles the expand-all label' do
    html = page_html('/woods/impact', focus: 'User', depth: 2)
    runner = rows_runner
    expect(run_page(html, runner: runner)).to eq('entered' => true, 'first' => 'collapse all', 'second' => 'expand all',
                                                 'header' => 'details')
  end

  it 'narrows the filter matrix to the filters on this action' do
    html = page_html('/woods/units/controller/UsersController/passage', action_name: 'show')
    runner = matrix_runner
    result = run_page(html, runner: runner)
    expect(result['shown']).to eq(result['on'])
    expect(result['rail']).to include('#fm')
  end

  it 'draws every timeline dot on screen at 390' do
    html = page_html('/woods/history', units: %w[job:ApplicationJob mailer:MailingListMailer])
    runner = timeline_runner
    expect(run_page(html, runner: runner, width: 390, height: 740)).to eq('dots' => true, 'off' => 0)
  end

  # The page scripts, one per example in order.
  def sheet_runner
    <<~JS
      const toggle = document.querySelector(".bar .menu-toggle")
      const before = document.querySelectorAll("nav.tree").length
      toggle.click()
      await settle(100)
      const rows = [...document.querySelectorAll(".sheet nav.tree [data-tree-target=row]")]
      const folded = rows.filter((row, i) => row.classList.contains("d") && row.getAttribute("aria-expanded") === "false" && rows[i + 1] && +rows[i + 1].dataset.level > +row.dataset.level)
      const current = document.querySelector(".sheet nav.tree [aria-current]")
      const visible = () => rows.filter(shown).length
      const start = visible()
      const filter = document.querySelector(".sheet nav.tree input.filter")
      filter.value = "no-such-path"
      filter.dispatchEvent(new Event("input", { bubbles: true }))
      const none = document.querySelector(".sheet nav.tree [data-tree-target=status]").textContent
      filter.value = ""
      filter.dispatchEvent(new Event("input", { bubbles: true }))
      report({
        toggle: shown(toggle), before, trees: document.querySelectorAll("nav.tree").length,
        foldedHideChildren: folded.length > 0 && folded.every((dir) => rows[rows.indexOf(dir) + 1].hidden),
        current: current?.dataset.path, currentShown: shown(current), none, restored: visible() === start,
        cleared: document.querySelector(".sheet nav.tree [data-tree-target=status]").textContent
      })
    JS
  end

  def desktop_files_only_runner
    <<~JS
      document.querySelector(".bar .menu-toggle").click()
      await settle(100)
      report({
        sheetRails: document.querySelectorAll(".sheet nav.rail").length,
        pageRails: document.querySelectorAll(".body > nav.rail").length,
        asideHidden: document.querySelector(".sheet .eyebrow.aside").hidden
      })
    JS
  end

  def sheet_focus_runner
    <<~JS
      const toggle = document.querySelector('.bar .menu-toggle')
      toggle.focus(); toggle.click(); await settle(100)
      const close = document.querySelector('[data-sheet-target=close]')
      const closeFocused = document.activeElement === close
      key(close, { key: 'Tab', shiftKey: true })
      const trapped = document.querySelector('.sheet').contains(document.activeElement)
      key(document.activeElement, { key: 'Tab' })
      const wrapped = document.activeElement === close
      key(close, { key: 'Escape' })
      const returned = document.activeElement === toggle && toggle.getAttribute('aria-expanded') === 'false'
      toggle.click(); await settle(100)
      report({ openers: document.querySelectorAll('[data-action~="sheet#open"]').length,
        visible: shown(toggle), closeFocused, trapped, wrapped, returned,
        trees: document.querySelectorAll('.sheet nav.tree').length })
    JS
  end

  def phone_runner
    <<~JS
      const destinations = #{destinations.to_json}
      const input = document.querySelector(".bar-search input.q")
      document.querySelector(".bar-search > span[aria-hidden]").click()
      const search = { tap: document.activeElement === input, width: Math.round(input.getBoundingClientRect().width) }
      document.body.focus(); input.blur()
      const slash = key(document.body, { key: "/", code: "Slash" })
      search.slash = document.activeElement === input && slash.defaultPrevented
      input.blur(); key(document.body, { key: "Escape" })
      const status = [...document.querySelectorAll(".status")].pop()
      const right = status.getBoundingClientRect().right
      const clipped = [...status.children].filter((item) => item.getBoundingClientRect().right > right + 1).length
      const more = document.querySelector(".bottom-nav details.more-nav")
      more.querySelector("summary").click()
      const nav = [...document.querySelectorAll(".bottom-nav a")].filter(shown).map((a) => a.textContent.trim())
        .filter((name) => destinations.includes(name))
      more.open = false
      const size = (el) => { const r = el.getBoundingClientRect(); return [Math.round(r.width), Math.round(r.height)] }
      const toggle = size(document.querySelector(".bar .menu-toggle"))
      const aa = size([...document.querySelectorAll(".display-toggle")].find(shown))
      document.querySelector(".bar .menu-toggle").click()
      await settle(100)
      const close = document.querySelector(".sheet [data-sheet-target=close]").getBoundingClientRect()
      const filter = document.querySelector(".sheet nav.tree input.filter").getBoundingClientRect()
      report({
        search, clipped, toggle, aa, nav,
        sheetNav: [...document.querySelectorAll(".sheet a")].filter((a) => destinations.includes(a.textContent.trim())).length,
        closeInView: close.top >= 0 && close.bottom <= innerHeight, filterInView: filter.top >= 0 && filter.bottom <= innerHeight,
        focus: document.activeElement === document.querySelector(".sheet [data-sheet-target=close]")
      })
    JS
  end

  def tablet_runner
    <<~JS
      const destinations = #{destinations.to_json}
      const rail = [...document.querySelectorAll("nav.activity-rail a.rail-link")].filter(shown)
      const bottom = [...document.querySelectorAll("nav.bottom-nav a")].filter(shown).length
      document.querySelector(".bar .menu-toggle").click()
      await settle(100)
      report({ rail: rail.map((a) => a.textContent.trim()), bottom,
        current: rail.filter((a) => a.getAttribute("aria-current") === "page").map((a) => a.textContent.trim()),
        sheet: [...document.querySelectorAll(".sheet a")].filter((a) => destinations.includes(a.textContent.trim())).length })
    JS
  end

  def trail_runner
    <<~JS
      sessionStorage.setItem("woods-map.trail", JSON.stringify([
        { title: "User", href: "/woods/units/model/User/schema" }, { title: "", href: "/woods/landscape" },
        { title: "UsersController#index", href: "/woods/units/controller/UsersController/passage" }]))
      const trail = document.querySelector("[data-controller~=trail]")
      trail.removeAttribute("data-controller"); await settle(); trail.setAttribute("data-controller", "trail"); await settle()
      const links = [...document.querySelectorAll("[data-trail-target=list] a")].map((a) => a.textContent)
      key(document.body, { key: "/", code: "Slash", shiftKey: true })
      await settle()
      report({ links, help: document.getElementById("wm-keyboard-help").open, keys: document.querySelectorAll("[data-controller~=keys]").length })
    JS
  end

  def rows_runner
    <<~JS
      key(document.body, { key: "j" })
      const entered = !!document.activeElement.closest("[data-controller~=rows] tbody tr")
      const control = document.querySelector('[data-action~="rows#expandAll"]')
      control.click()
      const first = control.textContent
      control.click()
      report({ entered, first, second: control.textContent,
        header: document.querySelector("#aff")?.closest("section")?.querySelector("th.tg")?.textContent })
    JS
  end

  def matrix_runner
    <<~JS
      const section = document.querySelector("#fm").closest("section")
      const rows = [...section.querySelectorAll("tbody tr")]
      section.querySelector("[data-matrix-target=toggle]").click()
      report({ rows: rows.length, shown: rows.filter(shown).length, on: rows.filter((row) => row.querySelector("td.cur.on")).length,
        rail: [...document.querySelectorAll("nav.rail a")].map((a) => a.getAttribute("href")).filter((href) => href.startsWith("#")) })
    JS
  end

  def timeline_runner
    <<~JS
      const dots = [...document.querySelectorAll(".tl-dot")]
      report({ dots: dots.length > 0, off: dots.filter((dot) => { const r = dot.getBoundingClientRect(); return r.left < 0 || r.right > innerWidth }).length })
    JS
  end
end
