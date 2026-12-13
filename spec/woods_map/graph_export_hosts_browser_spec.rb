# frozen_string_literal: true

require 'base64'
require 'erb'
require 'open3'
require 'tmpdir'
require_relative '../support/trail_index'

# Browser-side module script executed inside actual Rails-rendered graph host pages.
module GraphExportHostRunner
  SOURCE = <<~JS
    import { Application } from "@hotwired/stimulus"
    import GraphController from "graph_controller"

    const payloadNode = document.getElementById("export-host-payload")
    const expectedUrl = payloadNode.dataset.graphUrl
    const payloadText = payloadNode.textContent
    const host = document.querySelector('[data-controller~="graph"]')
    let failNextFetch = false

    window.fetch = async (url) => {
      if (String(url) !== expectedUrl) return { ok: false, status: 404, json: async () => ({}) }
      if (failNextFetch) return { ok: false, status: 503, json: async () => ({}) }
      return { ok: true, status: 200, json: async () => JSON.parse(payloadText) }
    }

    const isVisible = (el) => {
      if (!el || el.closest("[hidden]")) return false
      const style = getComputedStyle(el)
      if (style.display === "none" || style.visibility === "hidden") return false
      const rect = el.getBoundingClientRect()
      return rect.width > 0 && rect.height > 0
    }

    const snap = () => {
      const panel = host.querySelector('[data-graph-target="panel"]')
      const fallback = host.querySelector('[data-graph-target="fallback"]')
      const btn = host.querySelector('[data-graph-target="flowchart"]')
      const all = Array.from(host.querySelectorAll("details.dia-export"))
      const visible = all.filter(isVisible)
      const inPanel = Array.from(panel.querySelectorAll("details.dia-export"))
      const inFallback = Array.from(fallback.querySelectorAll("details.dia-export"))
      const menu = visible[0] || all[0]
      const mmd = menu?.querySelector("a[data-mermaid-url][download]")
      const copy = menu?.querySelector('button[data-controller~="copy"]')
      const outside = Array.from(document.querySelectorAll("details.dia-export")).filter((el) => !host.contains(el))
      return {
        total: all.length, visible: visible.length, inPanel: inPanel.length, inFallback: inFallback.length,
        visibleInPanel: inPanel.filter(isVisible).length, visibleInFallback: inFallback.filter(isVisible).length,
        panelHidden: panel.hidden, fallbackHidden: fallback.hidden,
        ariaControls: btn?.getAttribute("aria-controls") || null, ariaPressed: btn?.getAttribute("aria-pressed") || null,
        hasCopy: !!copy, mmdHref: mmd?.getAttribute("href") || null, mmdDownload: mmd?.getAttribute("download") || null,
        outsideExports: outside.length
      }
    }

    const waitFor = async (predicate, limit = 200) => {
      for (let i = 0; i < limit; i++) {
        if (predicate()) return true
        await new Promise((resolve) => setTimeout(resolve, 25))
      }
      return false
    }

    async function run() {
      const initial = snap()
      const app = Application.start()
      app.register("graph", GraphController)
      await waitFor(() => host.dataset.graphDrawn === "true" || host.dataset.graphError === "error")
      const controller = app.getControllerForElementAndIdentifier(host, "graph")
      const btn = host.querySelector('[data-graph-target="flowchart"]')
      const enhanced = snap()
      btn.click()
      const mermaidView = snap()
      btn.click()
      const returned = snap()
      failNextFetch = true
      await controller.load()
      const failed = snap()
      failNextFetch = false
      delete host.dataset.graphDrawn
      await controller.load()
      const repeatEnhanced = snap()
      btn.click()
      const repeatMermaid = snap()
      failNextFetch = true
      await controller.load()
      const repeatFailed = snap()
      return {
        pickedInitialized: controller?.picked instanceof Map,
        initial, enhanced, mermaidView, returned, failed, repeatEnhanced, repeatMermaid, repeatFailed
      }
    }

    const out = document.getElementById("export-host-result")
    run().then(
      (res) => { out.textContent = JSON.stringify(res) },
      (err) => { out.textContent = JSON.stringify({ error: String(err?.stack || err) }) }
    )
  JS
end

# Browser-side reachability, geometry, keyboard, copy, and download probe.
module GraphExportPopupRunner
  SOURCE = <<~JS
    import { Application } from "@hotwired/stimulus"
    import GraphController from "graph_controller"
    import CopyController from "copy_controller"

    const payloadNode = document.getElementById("export-host-payload")
    const expectedUrl = payloadNode.dataset.graphUrl, expectedMmdUrl = payloadNode.dataset.mmdUrl || ""
    const mmdText = document.getElementById("export-host-mmd")?.textContent || ""
    const payloadText = payloadNode.textContent, host = document.querySelector('[data-controller~="graph"]')
    let failNextFetch = false, copied = null
    Object.defineProperty(navigator, "clipboard", {
      configurable: true, value: { writeText: async (text) => { copied = text } }
    })
    window.fetch = async (url) => {
      const target = String(url)
      if (expectedMmdUrl && target === expectedMmdUrl) return { ok: true, status: 200, text: async () => mmdText }
      if (target !== expectedUrl) return { ok: false, status: 404, json: async () => ({}) }
      if (failNextFetch) return { ok: false, status: 503, json: async () => ({}) }
      return { ok: true, status: 200, json: async () => JSON.parse(payloadText) }
    }
    const isVisible = (el) => {
      if (!el || el.closest("[hidden]")) return false
      const s = getComputedStyle(el), r = el.getBoundingClientRect()
      return s.display !== "none" && s.visibility !== "hidden" && r.width > 0 && r.height > 0
    }
    const rectObj = (el) => el.getBoundingClientRect().toJSON()
    const sameRect = (a, b) => ["left", "top", "width", "height"].every((k) => Math.abs(a[k] - b[k]) <= 0.5)
    const nodeCoords = (c) => (c?.cy ? c.cy.nodes().map((n) => ({ id: n.id(), ...n.renderedPosition() })) : [])
    const sameNodes = (a, b) => a.length === b.length && a.every((n, i) => (
      n.id === b[i].id && Math.abs(n.x - b[i].x) <= 0.5 && Math.abs(n.y - b[i].y) <= 0.5
    ))
    const hitCheck = (el) => {
      const r = el.getBoundingClientRect(), at = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2)
      return { hit: Boolean(at && (at === el || el.contains(at))), tag: at?.tagName || null }
    }
    const waitFor = async (pred, limit = 200) => {
      for (let i = 0; i < limit; i++) { if (pred()) return true; await new Promise((r) => setTimeout(r, 25)) }
      return false
    }
    const probeMenu = async (ctrl) => {
      const menu = Array.from(host.querySelectorAll("details.dia-export")).find(isVisible)
      const summary = menu.querySelector("summary"), popup = menu.querySelector(".dia-export-menu")
      const dh = menu.closest(".dh"), tools = menu.closest(".tools")
      const copyBtn = popup.querySelector('button[data-controller~="copy"]:not([data-pr-comment])')
      const mmdLink = popup.querySelector("a[data-mermaid-url][download]")
      window.scrollTo(0, Math.max(0, dh.getBoundingClientRect().top + window.scrollY - 160))
      const closedOverflow = document.documentElement.scrollWidth > window.innerWidth
      const beforeDh = rectObj(dh), beforeTools = rectObj(tools), beforeNodes = nodeCoords(ctrl)
      summary.focus({ preventScroll: true })
      summary.click()
      const openOverflow = document.documentElement.scrollWidth > window.innerWidth
      const openDh = rectObj(dh), openTools = rectObj(tools), openNodes = nodeCoords(ctrl), pr = rectObj(popup)
      const container = document.body.getBoundingClientRect()
      const popupInViewport = pr.left >= container.left && pr.right <= container.right &&
        pr.left >= 0 && pr.right <= window.innerWidth &&
        pr.top >= 0 && pr.bottom <= window.innerHeight
      const copyHit = copyBtn ? hitCheck(copyBtn) : null, mmdHit = mmdLink ? hitCheck(mmdLink) : null
      let copyRes = null, mmdRes = null
      if (copyBtn) {
        copied = null; delete copyBtn.dataset.copied
        const tabbable = copyBtn.tabIndex >= 0 && !copyBtn.disabled &&
          Boolean(summary.compareDocumentPosition(copyBtn) & 4)
        copyBtn.focus({ preventScroll: true }); const focused = document.activeElement === copyBtn
        copyBtn.click()
        await waitFor(() => copied !== null && copyBtn.dataset.copied === "true", 60)
        copyRes = { hit: copyHit.hit, tag: copyHit.tag, tabbable, focused, copiedOk: copyBtn.dataset.copied === "true",
          copiedText: copied, hasInlineText: copyBtn.hasAttribute("data-copy-text-value"),
          copyUrl: copyBtn.getAttribute("data-copy-url-value") }
      }
      if (mmdLink) {
        const tabbable = mmdLink.tabIndex >= 0 && Boolean(summary.compareDocumentPosition(mmdLink) & 4)
        mmdLink.focus({ preventScroll: true }); const focused = document.activeElement === mmdLink
        let clicked = false
        mmdLink.addEventListener("click", (e) => { clicked = true; e.preventDefault() }, { once: true })
        mmdLink.click()
        mmdRes = { hit: mmdHit.hit, tag: mmdHit.tag, tabbable, focused, clicked, href: mmdLink.getAttribute("href"),
          download: mmdLink.getAttribute("download"), rel: mmdLink.getAttribute("rel"),
          type: mmdLink.getAttribute("type") }
      }
      summary.click()
      const afterDh = rectObj(dh), afterTools = rectObj(tools), afterNodes = nodeCoords(ctrl)
      return { closedOverflow, openOverflow, popupInViewport, menuText: popup.textContent.trim(),
        dhUnchanged: sameRect(beforeDh, openDh) && sameRect(beforeDh, afterDh),
        toolsUnchanged: sameRect(beforeTools, openTools) && sameRect(beforeTools, afterTools),
        nodesUnchanged: sameNodes(beforeNodes, openNodes) && sameNodes(beforeNodes, afterNodes),
        copy: copyRes, mmd: mmdRes }
    }
    async function run() {
      const app = Application.start()
      app.register("graph", GraphController); app.register("copy", CopyController)
      await waitFor(() => host.dataset.graphDrawn === "true" || host.dataset.graphError === "error")
      const ctrl = app.getControllerForElementAndIdentifier(host, "graph"), enhanced = await probeMenu(ctrl)
      failNextFetch = true; await ctrl.load()
      return { containerWidth: document.body.clientWidth, viewportWidth: window.innerWidth,
        enhanced, failed: await probeMenu(ctrl) }
    }
    const out = document.getElementById("export-host-result")
    run().then((r) => { out.textContent = JSON.stringify(r) },
      (e) => { out.textContent = JSON.stringify({ error: String(e?.stack || e) }) })
  JS
end

# Runs actual Rails-rendered graph host pages with shipped Stimulus and GraphController
# in headless Chromium, mocking fetch only to feed the published JSON endpoint response.
module GraphExportHostBrowser
  ROOT = File.expand_path('../..', __dir__)

  module_function

  def run(page_html:, graph_url:, payload_json:, **options)
    Dir.mktmpdir('woods-map-export-hosts') do |directory|
      fixture = File.join(directory, 'host.html')
      html = document_html(page_html: page_html, graph_url: graph_url, payload_json: payload_json, **options)
      File.write(fixture, html)
      args = chromium_args(directory, fixture, size: options.fetch(:size, '1440,900'))
      output, _error, status = Open3.capture3(*args)
      result = Nokogiri::HTML(output).at_css('#export-host-result')
      raise 'Graph export host browser check failed' unless status.success? && result && !result.text.empty?

      JSON.parse(result.text)
    end
  end

  def chromium_args(directory, fixture, size: '1440,900')
    width, height = size.split(',').map(&:to_i)
    # Reserve space for classic scrollbars; assertions use the exact body/container width.
    [
      ENV.fetch('WOODS_MAP_BROWSER'), '--headless', '--disable-gpu', '--disable-background-networking',
      '--no-first-run', '--virtual-time-budget=15000', "--window-size=#{width + 64},#{height}",
      "--user-data-dir=#{File.join(directory, 'profile')}", '--dump-dom', "file://#{fixture}"
    ]
  end

  def document_html(page_html:, graph_url:, payload_json:, **options)
    doc = Nokogiri::HTML(page_html)
    doc.css('link[rel="stylesheet"], script[type="importmap"], script[type="module"]').remove
    # Chromium CLI can clamp its viewport to 500px; test the requested CSS container honestly.
    width = options.fetch(:size, '1440,900').split(',').first.to_i
    body = doc.at_css('body')
    body['style'] = "#{body['style']};width:#{width}px;max-width:100%;margin-left:0;margin-right:0"
    html = doc.to_html
    html = html.sub('</head>') { "#{head_assets}</head>" }
    html.sub('</body>') { "#{body_runner(graph_url: graph_url, payload_json: payload_json, **options)}</body>" }
  end

  def head_assets
    "<style>#{inline_styles}</style><script type=\"importmap\">#{importmap_json}</script>"
  end

  def body_runner(graph_url:, payload_json:, **options)
    escaped_url = ERB::Util.html_escape(graph_url)
    escaped_mmd = ERB::Util.html_escape(options[:mmd_url].to_s)
    escaped_json = payload_json.gsub('</', '<\/')
    runner = options.fetch(:runner, GraphExportHostRunner::SOURCE)
    "<script id=\"export-host-payload\" type=\"application/json\" data-graph-url=\"#{escaped_url}\" " \
      "data-mmd-url=\"#{escaped_mmd}\">#{escaped_json}</script>#{mmd_script_tag(options[:mmd_body])}" \
      "<pre id=\"export-host-result\"></pre><script type=\"module\">#{runner}</script>"
  end

  def mmd_script_tag(mmd_body)
    return '' unless mmd_body

    "<script id=\"export-host-mmd\" type=\"text/plain\">#{mmd_body.gsub('</', '<\/')}</script>"
  end

  def inline_styles
    %w[tokens.css map.css].map { |name| read_asset("app/assets/stylesheets/woods_map/#{name}") }.join("\n")
  end

  def importmap_json
    JSON.generate(
      imports: {
        '@hotwired/stimulus' => data_module('vendor/javascript/stimulus.js'),
        'cytoscape' => data_module('vendor/javascript/cytoscape.esm.min.mjs'),
        'graph_controller' => data_module('app/javascript/woods_map/controllers/graph_controller.js'),
        'copy_controller' => data_module('app/javascript/woods_map/controllers/copy_controller.js')
      }
    )
  end

  def data_module(path)
    "data:text/javascript;base64,#{Base64.strict_encode64(read_asset(path))}"
  end

  def read_asset(path)
    File.read(File.join(ROOT, path), encoding: 'UTF-8')
  end
end

RSpec.describe 'Shared graph-host Export menu in Chromium', type: :request do
  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  def run_rendered_host(path)
    get path
    expect(response).to have_http_status(:ok)
    page_html = response.body
    graph_url = html_response_document.at_css('[data-controller~="graph"]')['data-graph-url-value']
    get graph_url
    expect(response).to have_http_status(:ok)
    GraphExportHostBrowser.run(page_html: page_html, graph_url: graph_url, payload_json: response.body)
  end

  def probe_rendered_host(path, width: 1440)
    get path
    expect(response).to have_http_status(:ok)
    page_html = response.body
    doc = html_response_document
    graph_url = doc.at_css('[data-controller~="graph"]')['data-graph-url-value']
    mmd_url = doc.at_css('details.dia-export a[data-mermaid-url]')&.[]('href')
    mmd_body = fetch_optional_mmd(mmd_url)
    get graph_url
    expect(response).to have_http_status(:ok)
    GraphExportHostBrowser.run(page_html: page_html, graph_url: graph_url, payload_json: response.body,
                               size: "#{width},1000", runner: GraphExportPopupRunner::SOURCE,
                               mmd_url: mmd_url, mmd_body: mmd_body)
  end

  def fetch_optional_mmd(mmd_url)
    return nil unless mmd_url

    get mmd_url
    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('text/plain')
    response.body
  end

  def stable_popup_state
    {
      'closedOverflow' => false, 'openOverflow' => false, 'popupInViewport' => true,
      'dhUnchanged' => true, 'toolsUnchanged' => true, 'nodesUnchanged' => true
    }
  end

  def reachable_copy_state
    { 'hit' => true, 'tabbable' => true, 'focused' => true, 'copiedOk' => true }
  end

  def reachable_mmd_state
    {
      'hit' => true, 'tabbable' => true, 'focused' => true, 'clicked' => true,
      'rel' => 'alternate', 'type' => 'text/plain'
    }
  end

  def fallback_state(aria_controls:)
    {
      'total' => 1, 'visible' => 1, 'inPanel' => 0, 'inFallback' => 1,
      'visibleInPanel' => 0, 'visibleInFallback' => 1, 'panelHidden' => true,
      'fallbackHidden' => false, 'ariaControls' => aria_controls, 'ariaPressed' => 'false', 'hasCopy' => true
    }
  end

  def panel_state(aria_controls:, mermaid_view: false)
    {
      'total' => 1, 'visible' => 1, 'inPanel' => 1, 'inFallback' => 0,
      'visibleInPanel' => 1, 'visibleInFallback' => 0, 'panelHidden' => false,
      'fallbackHidden' => !mermaid_view, 'ariaControls' => aria_controls,
      'ariaPressed' => mermaid_view.to_s, 'hasCopy' => true
    }
  end

  shared_examples 'a single-Export graph host' do |path, aria_controls:, mmd: true|
    let(:states) { run_rendered_host(path) }

    it 'keeps one visible Export menu across initial, enhanced, Mermaid view, and return' do
      expect(states['pickedInitialized']).to be(true)
      expect(states['initial']).to include(fallback_state(aria_controls: aria_controls))
      expect(states['enhanced']).to include(panel_state(aria_controls: aria_controls))
      expect(states['mermaidView']).to include(panel_state(aria_controls: aria_controls, mermaid_view: true))
    end

    it 'restores one visible Export menu on failure and repeated toggle/fail cycles' do
      expect(states['returned']).to include(panel_state(aria_controls: aria_controls))
      expect(states['failed']).to include(fallback_state(aria_controls: aria_controls))
      expect(states['repeatMermaid']).to include(panel_state(aria_controls: aria_controls, mermaid_view: true))
      expect(states['repeatFailed']).to include(fallback_state(aria_controls: aria_controls))
    end

    it 'preserves valid .mmd download attributes and leaves unrelated exports intact' do
      all_states = states.values_at('initial', 'enhanced', 'mermaidView', 'returned', 'failed',
                                    'repeatEnhanced', 'repeatMermaid', 'repeatFailed')
      expect(all_states.pluck('outsideExports').uniq.size).to eq(1)
      if mmd
        expect(all_states.pluck('mmdHref').uniq).to contain_exactly(include('.mmd'))
        expect(all_states.pluck('mmdDownload').uniq).to contain_exactly(end_with('.mmd'))
      else
        expect(all_states.pluck('mmdHref').uniq).to eq([nil])
      end
    end
  end

  shared_examples 'a pointer-reachable Export menu' do |path, width:, mmd: true|
    let(:probe) { probe_rendered_host(path, width: width) }

    it "keeps the popup unclipped and frame-stable in a #{width}px layout container" do
      expect(probe['containerWidth']).to eq(width)
      expect(probe['viewportWidth']).to be >= width
      expect(probe['enhanced']).to include(stable_popup_state)
      expect(probe['failed']).to include(stable_popup_state)
    end

    it "reaches copy by center point-hit and keyboard in enhanced and failed states at #{width}px" do
      %w[enhanced failed].each do |state|
        expect(probe.dig(state, 'copy')).to include(reachable_copy_state)
        expect(probe.dig(state, 'copy', 'copiedText')).to include('flowchart')
      end
    end

    if mmd
      it "activates the .mmd link by center point-hit in enhanced and failed states at #{width}px" do
        %w[enhanced failed].each do |state|
          expect(probe.dig(state, 'mmd')).to include(reachable_mmd_state)
          expect(probe.dig(state, 'mmd', 'download')).to end_with('.mmd')
        end
      end
    else
      it "omits the .mmd link at #{width}px" do
        expect(probe.dig('enhanced', 'mmd')).to be_nil
        expect(probe.dig('failed', 'mmd')).to be_nil
      end
    end
  end

  context 'with the unit Graph tab host' do
    it_behaves_like 'a single-Export graph host', '/woods/units/model/User/graph',
                    aria_controls: 'graph-flowchart', mmd: true

    [1440, 390].each do |width|
      it_behaves_like 'a pointer-reachable Export menu', '/woods/units/model/User/graph',
                      width: width, mmd: true
    end
  end

  context 'with the fullscreen Graph page host' do
    it_behaves_like 'a single-Export graph host', '/woods/graph?centre=User&type=model',
                    aria_controls: 'graph-flowchart', mmd: true

    [1440, 390].each do |width|
      it_behaves_like 'a pointer-reachable Export menu', '/woods/graph?centre=User&type=model',
                      width: width, mmd: true
    end
  end

  context 'with the Impact Graph lens host' do
    it_behaves_like 'a single-Export graph host', '/woods/impact?focus=User&lens=graph',
                    aria_controls: 'graph-flowchart', mmd: false

    [1440, 390].each do |width|
      it_behaves_like 'a pointer-reachable Export menu', '/woods/impact?focus=User&lens=graph',
                      width: width, mmd: false
    end
  end

  context 'with the pinned Trail graph host' do
    include TrailIndex

    it_behaves_like 'a single-Export graph host',
                    '/woods/trail?pin%5B%5D=model:Post&pin%5B%5D=job:NotifySubscribersJob' \
                    '&pin%5B%5D=mailer:MailingListMailer',
                    aria_controls: 'trail-graph-flowchart', mmd: true

    [1440, 960, 640, 390].each do |width|
      it_behaves_like 'a pointer-reachable Export menu',
                      '/woods/trail?pin%5B%5D=model:Post&pin%5B%5D=job:NotifySubscribersJob' \
                      '&pin%5B%5D=mailer:MailingListMailer',
                      width: width, mmd: true
    end
  end

  context 'with a refused diagram over the node budget' do
    before { stub_const('WoodsMap::Neighbourhood::NODE_BUDGET', 2) }

    let(:probe) { probe_rendered_host('/woods/units/model/User/graph', width: 1440) }

    it 'omits the .mmd link while keeping the copy control point-hit reachable' do
      expect(probe['enhanced']).to include(stable_popup_state.merge('mmd' => nil))
      expect(probe.dig('enhanced', 'menuText')).to include('no .mmd over the budget')
      expect(probe.dig('enhanced', 'copy')).to include(reachable_copy_state.merge('hasInlineText' => true))
      expect(probe.dig('enhanced', 'copy', 'copiedText')).to include('flowchart')
    end
  end

  context 'with an oversized Mermaid diagram' do
    before { stub_const('WoodsMap::MermaidExport::INLINE_BYTES', 1) }

    let(:probe) { probe_rendered_host('/woods/units/model/User/graph', width: 1440) }

    it 'copies from the .mmd URL instead of inlining while keeping controls point-hit reachable' do
      expect(probe['enhanced']).to include(stable_popup_state)
      expect(probe.dig('enhanced', 'copy'))
        .to include(reachable_copy_state.merge('hasInlineText' => false, 'copyUrl' => include('.mmd')))
      expect(probe.dig('enhanced', 'copy', 'copiedText')).to include('flowchart')
      expect(probe.dig('enhanced', 'mmd')).to include(reachable_mmd_state)
    end
  end
end
