# frozen_string_literal: true

require_relative 'support/browser_page'
require_relative 'support/hover_card_index'

RSpec.describe 'Code, connections, and mobile 390px regressions in Chromium', type: :request do
  include WoodsMap::BrowserPage
  include HoverCardIndex

  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  it 'copies raw Ruby source only across lines 3-8 and keeps #L14 distinct from #L3-L8' do
    get '/woods/units/model/Caller?lens=written'
    report = run_page(response.body, width: 1280, runner: source_copy_and_range_runner)

    expect(report['copied']).to eq(report['expectedRaw'])
    expect(report['singleHash']).to eq('#L14')
    expect(report['rangeHash']).to eq('#L3-L8')
    expect(report['collapsedSameLine']).to eq('#L8')
  end

  it 'gives wrapped Connections tile links a full clickable box and discloses +N more rows' do
    get '/woods/units/model/Caller?lens=written'
    report = run_page(response.body, width: 390, runner: connections_runner)

    expect(report['wrappedHitLink']).to be(true)
    expect(report['disclosedOpen']).to be(true)
    expect(report['disclosedLinksVisible']).to be(true)
  end

  it 'lazy-loads the Files sheet tree at 390px and removes the loading status' do
    get '/woods/units/model/Caller?lens=written'
    page_html = response.body
    get '/woods/tree', params: { gen: 1 }
    tree_html = response.body
    report = run_page(page_html, width: 390, fetches: { '/woods/tree' => tree_html }, runner: files_sheet_runner)

    expect(report).to eq('sheetOpen' => true, 'treeLoaded' => true, 'statusRemoved' => true)
  end

  it 'keeps the active Impact Tests tab unclipped at 390px' do
    get '/woods/impact', params: { focus: 'Caller', lens: 'tests' }
    report = run_page(response.body, width: 390, runner: impact_tests_tab_runner)

    expect(report['hasCurrent']).to be(true)
    expect(report['unclipped']).to be(true)
  end

  it 'keeps the 390px peek drawer inside the code region' do
    get '/woods/units/model/Caller?lens=written'
    html = response.body
    get '/woods/units/model/Domain::Widget/peek'
    peek = response.body
    report = run_page(html, width: 390, fetches: { '/peek' => peek }, runner: peek_390_runner)

    expect(report).to eq('inside' => true, 'back' => true)
  end

  it 'highlights rows 3..8, returns promptly on huge finite ranges, and rejects unsafe or infinite endpoints' do
    report = WoodsMap::BrowserSession.run(reveal_range_fixture, fragment: '#L3-L8')

    expect(report.except('hugeElapsedMs')).to eq(
      'rangeRows' => %w[L3 L4 L5 L6 L7 L8],
      'reversedRows' => %w[L3 L4 L5 L6 L7 L8],
      'singleAnchorRows' => [],
      'hugeRangeRows' => %w[L3 L4 L5 L6 L7 L8 L9 L10 L11 L12 L13 L14],
      'unsafeRows' => [],
      'infiniteRows' => [],
      'zeroRows' => []
    )
    expect(report['hugeElapsedMs']).to be < 1000
  end

  def source_copy_and_range_runner
    <<~JS
      const cv = document.querySelector(".cv")
      const rows = [...cv.querySelectorAll(".row[id]")]
      while (rows.length < 14) {
        const n = rows.length + 1
        const row = document.createElement("div")
        row.className = "row contents"
        row.id = `L${n}`
        row.innerHTML = `<div class="heat"><i></i></div><div class="ln">${n}</div><div class="src">  line_${n} = ${n}</div><div class="mg"><b>note ${n}</b></div>`
        cv.appendChild(row)
        rows.push(row)
      }
      const range = document.createRange()
      range.setStart(cv.querySelector("#L3 .src").firstChild, 0)
      const endSrc = cv.querySelector("#L8 .src")
      range.setEnd(endSrc, endSrc.childNodes.length)
      const sel = window.getSelection()
      sel.removeAllRanges()
      sel.addRange(range)
      let copied = null
      const dt = new DataTransfer()
      const ev = new ClipboardEvent("copy", { bubbles: true, cancelable: true, clipboardData: dt })
      cv.querySelector("#L3 .src").dispatchEvent(ev)
      copied = ev.clipboardData.getData("text/plain")
      const expectedRaw = [3, 4, 5, 6, 7, 8].map((n) => cv.querySelector(`#L${n} .src`).textContent).join("\\n")
      cv.querySelector("#L14 > .ln").click()
      const singleHash = window.location.hash
      cv.querySelector("#L3 > .ln").click()
      cv.querySelector("#L8 > .ln").dispatchEvent(new MouseEvent("click", { bubbles: true, shiftKey: true }))
      const rangeHash = window.location.hash
      cv.querySelector("#L8 > .ln").click()
      cv.querySelector("#L8 > .ln").dispatchEvent(new MouseEvent("click", { bubbles: true, shiftKey: true }))
      const collapsedSameLine = window.location.hash
      report({ copied, expectedRaw, singleHash, rangeHash, collapsedSameLine })
    JS
  end

  def connections_runner
    <<~JS
      let dd = document.querySelector("#unit-references .facts dd .fact-value")
      if (!dd) {
        const sec = document.createElement("section")
        sec.id = "unit-references"
        sec.innerHTML = `<div class="facts"><div><span class="eyebrow">Used by</span><dl><dt>models</dt><dd><div class="fact-value"></div></dd></dl></div></div>`
        document.querySelector(".main").appendChild(sec)
        dd = sec.querySelector(".fact-value")
      }
      dd.innerHTML = `<a id="wrap-link" href="/woods/units/model/VeryLongNamespace::SubNamespace::TargetModel">VeryLongNamespace::<wbr>SubNamespace::<wbr>TargetModel</a> <details class="tile-more"><summary class="tile-more-toggle">+2 more</summary><span class="tile-more-list"><a href="/woods/units/model/ExtraOne">ExtraOne</a>, <a href="/woods/units/model/ExtraTwo">ExtraTwo</a></span></details>`
      await settle()
      const link = document.getElementById("wrap-link")
      link.scrollIntoView({ block: "center" })
      await settle()
      const rect = link.getBoundingClientRect()
      const hit = document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2)
      const details = dd.querySelector("details.tile-more")
      details.querySelector("summary").click()
      await settle()
      const moreLinks = [...details.querySelectorAll(".tile-more-list a")]
      report({
        wrappedHitLink: hit === link || link.contains(hit),
        disclosedOpen: details.open,
        disclosedLinksVisible: moreLinks.length === 2 && moreLinks.every((a) => a.getBoundingClientRect().height > 0)
      })
    JS
  end

  def files_sheet_runner
    <<~JS
      document.querySelector('[data-action~="sheet#open"]').click()
      await settle(120)
      const overlay = document.querySelector('[data-sheet-target="overlay"]')
      const tree = document.querySelector('[data-sheet-target="tree"] nav.tree')
      const status = document.querySelector('[data-sheet-target="treeStatus"]')
      report({ sheetOpen: !overlay.hidden, treeLoaded: !!tree, statusRemoved: !status })
    JS
  end

  def impact_tests_tab_runner
    <<~JS
      await settle(80)
      const tabs = document.querySelector(".tabs.page-tabs")
      const current = tabs?.querySelector('[aria-current="page"]')
      if (!tabs || !current) {
        report({ hasCurrent: false, unclipped: false })
      } else {
        const box = tabs.getBoundingClientRect()
        const rect = current.getBoundingClientRect()
        report({
          hasCurrent: true,
          unclipped: rect.left >= box.left - 1 && rect.right <= box.right - 15
        })
      }
    JS
  end

  def peek_390_runner
    <<~JS
      const link = document.querySelector(".cv .src a[href]")
      link.focus()
      key(link, { key: "p" })
      await settle(100)
      const box = document.querySelector(".cv .peek").getBoundingClientRect()
      const region = document.querySelector(".cvwrap").getBoundingClientRect()
      key(document.activeElement, { key: "Escape" })
      report({ inside: box.right <= region.right + 0.5 && box.left >= region.left - 0.5, back: document.activeElement === link })
    JS
  end

  def reveal_range_fixture
    root = File.expand_path('..', __dir__)
    styles = %w[tokens.css map.css].map do |name|
      File.read(File.join(root, 'app/assets/stylesheets/woods_map', name))
    end.join("\n")
    script = File.read(File.join(root, 'app/javascript/woods_map/controllers/reveal_controller.js'))
                 .sub(/\Aimport[^\n]+\n/, '').sub('export default class', 'class RevealController')
    "<!doctype html><html lang=\"en\"><head><style>#{styles}</style></head><body>" \
      "<script>class Controller {}\n#{script}\n(async () => {\n#{reveal_range_runner}\n})()</script></body></html>"
  end

  def reveal_range_runner
    <<~JS
      const rows = Array.from({ length: 14 }, (_, i) => `<div class="row contents" id="L${i + 1}"><div class="heat"><i></i></div><div class="ln">${i + 1}</div><div class="src">line ${i + 1}</div><div class="mg"></div></div>`).join("")
      document.body.className = "wm page"
      document.body.innerHTML = `<div class="cvwrap"><div class="cv codeview">${rows}</div></div><pre id="result"></pre>`
      const controller = new RevealController()
      controller.element = document.body
      controller.connect()
      const highlighted = () => [...document.querySelectorAll(".cv .row.row-hl")].map((row) => row.id)
      const applyHash = (hash) => { location.hash = hash; controller.reveal(); return highlighted() }
      await new Promise((resolve) => requestAnimationFrame(resolve))
      const rangeRows = highlighted()
      const reversedRows = applyHash("#L8-L3")
      const singleAnchorRows = applyHash("#L14")
      const t0 = performance.now()
      const hugeRangeRows = applyHash("#L3-L9007199254740991")
      const hugeElapsedMs = performance.now() - t0
      const unsafeRows = applyHash("#L3-L9007199254740992")
      const infiniteRows = applyHash(`#L3-L${"9".repeat(320)}`)
      const zeroRows = applyHash("#L0-L8")
      document.getElementById("result").textContent = JSON.stringify({
        rangeRows, reversedRows, singleAnchorRows, hugeRangeRows, hugeElapsedMs, unsafeRows, infiniteRows, zeroRows
      })
    JS
  end
end
