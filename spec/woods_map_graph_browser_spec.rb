# frozen_string_literal: true

require 'base64'
require 'open3'
require 'tmpdir'

# Runs the shipped graph controller in headless Chromium and reads back what it reports.
module GraphBrowserRun
  module_function

  # @return [Hash] the drawing run, once for every example that reads it
  def drawing
    @drawing ||= result.tap { |run| raise run['error'] if run['error'] }
  end

  # The drawing is timed without virtual time: the runner works synchronously before the
  # load event, when --dump-dom reads the page. The failure path waits on a fetch, so it
  # runs under a virtual time budget instead.
  def result(failure: false, runner: nil)
    Dir.mktmpdir('woods-map-graph') do |directory|
      fixture = File.join(directory, 'graph.html')
      File.write(fixture, fixture_html(runner: runner))
      output, _error, status = Open3.capture3(
        ENV.fetch('WOODS_MAP_BROWSER'), '--headless', '--disable-gpu', '--disable-background-networking',
        '--no-first-run', *(failure ? ['--virtual-time-budget=15000'] : []), '--window-size=1440,900',
        "--user-data-dir=#{File.join(directory, 'profile')}", '--dump-dom', "file://#{fixture}#{'#failure' if failure}"
      )
      result = Nokogiri::HTML(output).at_css('#result')
      raise 'Browser regression did not produce results' unless status.success? && result && !result.text.empty?

      JSON.parse(result.text)
    end
  end

  # The shipped controller, its import line removed, in a module script with the vendored
  # Cytoscape mapped in as a data URL: a page opened from a file cannot fetch modules beside it.
  def fixture_html(runner: nil)
    root = File.expand_path('..', __dir__)
    read = ->(path) { File.read(File.join(root, path), encoding: 'UTF-8') }
    styles = %w[tokens.css map.css].map { |name| read.call("app/assets/stylesheets/woods_map/#{name}") }.join("\n")
    cytoscape = Base64.strict_encode64(read.call('vendor/javascript/cytoscape.esm.min.mjs'))
    imports = { cytoscape: "data:text/javascript;base64,#{cytoscape}" }
    controller = read.call('app/javascript/woods_map/controllers/graph_controller.js')
                     .sub(/\Aimport[^\n]+\n/, '').sub('export default class', 'class GraphController')
    script = runner || read.call('spec/javascript/graph_runner.js')
    "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><style>#{styles}</style>" \
      "<script type=\"importmap\">#{JSON.generate(imports: imports)}</script></head>" \
      "<body><pre id=\"result\"></pre><script type=\"module\">import cytoscape from \"cytoscape\"\n" \
      "class Controller {}\n#{controller}\n#{script}</script></body></html>"
  end

  EXPORT_VISIBILITY_RUNNER = <<~JS
    document.body.className = "wm page"
    const body = document.createElement("div")
    body.innerHTML = `<div class="dia graph" hidden><div class="dh"><b>Connections</b><span class="gfacts"></span>
      <span class="tools"><button class="tool" type="button" aria-pressed="false">Mermaid view</button></span></div>
      <div class="gcanvas" tabindex="0"></div><p class="gstatus"></p></div><p class="cap refusal" hidden></p>
      <div id="graph-flowchart"><div class="dia"><div class="dh"><b>Connections</b><span class="tools">
      <details class="dia-export"><summary class="tool">Export ▾</summary><div class="dia-export-menu">
      <a class="tool" href="/x.mmd" download="x.mmd" data-mermaid-url="true">⤓ .mmd</a></div></details>
      <button class="tool" type="button" data-diagram-target="toggle">Mermaid source</button></span></div></div></div>`
    document.body.appendChild(body)
    const q = (sel) => body.querySelector(sel)
    const c = Object.assign(new GraphController(), {
      element: body, panelTarget: q(".dia.graph"), canvasTarget: q(".gcanvas"), hasCanvasTarget: true,
      factsTarget: q(".gfacts"), hasFactsTarget: true, statusTarget: q(".gstatus"), hasStatusTarget: true,
      messageTarget: q(".refusal"), hasMessageTarget: true, fallbackTarget: q("#graph-flowchart"),
      flowchartTarget: q(".dia.graph .tool"), hasFlowchartTarget: true
    })
    const snap = () => {
      const m = document.querySelectorAll("details.dia-export")
      return { total: m.length, inPanel: !!c.panelTarget.querySelector("details.dia-export"),
        inFallback: !!c.fallbackTarget.querySelector("details.dia-export"), visible: !!m[0] && !m[0].closest("[hidden]") }
    }
    const initial = snap()
    const data = { schema_version: 1, query: { centre: "Post", depth: 1, direction: "both" },
      elements: { nodes: [{ data: { id: "n0", identifier: "Post", label: "Post", type: "model", focus: true } }], edges: [] } }
    c.picked = new Map() // The fixture calls draw directly, bypassing connect's initialization.
    c.draw(cytoscape, data)
    const enhanced = snap()
    c.flowchart()
    const mermaidView = snap()
    c.fail(new Error("network"))
    document.getElementById("result").textContent = JSON.stringify({ initial, enhanced, mermaidView, failed: snap() })
  JS

  def export_visibility
    result(runner: EXPORT_VISIBILITY_RUNNER)
  end
end

# Real Chromium regressions for the Graph tab's canvas (M5). woods-map#7's exit criterion
# is a 300-unit neighbourhood drawn under 500 ms; the testbed's largest depth-2
# neighbourhood has about a hundred units, so the runner generates one at the endpoint's
# limits (300 units, 1,000 edges). The time is reported on every run and enforced when
# WOODS_MAP_GRAPH_BUDGET_MS is set, since a shared machine's load moves it.
RSpec.describe WoodsMap do
  before do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']
  end

  delegate :drawing, to: :GraphBrowserRun

  it 'draws every element of a 300-unit neighbourhood and times the first frame' do
    warn format('graph canvas, 300 units / 1000 edges: first draw %<ms>.1f ms (%<timings>s) after a %<warm>.1f ms ' \
                'warm-up; calibration loop (5e7 iterations) %<calibration>.1f ms',
                ms: drawing['ms'], warm: drawing['warmMs'], calibration: drawing['calibrationMs'],
                timings: drawing['timings'].map { |key, value| "#{key} #{value.round}" }.join(', '))
    expect(drawing).to include('drawn' => true, 'nodes' => 300, 'edges' => 1000, 'panelVisible' => true,
                               'fallbackVisible' => false, 'positionsVisible' => true, 'canvases' => be_positive)
    expect(drawing['ms']).to be_positive.and(be <= drawing['wall'])
    # The policy (M8) refuses inline <style>: Cytoscape must not inject its container sheet.
    expect(drawing['injectedStyles']).to eq(0)
    budget = ENV.fetch('WOODS_MAP_GRAPH_BUDGET_MS', nil)
    expect(drawing['ms']).to be < Float(budget) if budget
  end

  it 'moves along the edges with the arrow keys, opens with Enter and returns with Home' do
    expect(drawing).to include('focusSelected' => 'Post', 'handled' => true, 'rightIsDependency' => true,
                               'home' => 'Post')
    expect(drawing['opened']).to contain_exactly(start_with('Generated::Unit'))
    expect(drawing['status']).to include('Post, model, this unit', 'graph_analysis, per identifier')
  end

  it 'lights the edge of the list row in focus and moves between rows with the arrow keys' do
    expect(drawing).to include('lit' => ['e_0'], 'listMoved' => true)
  end

  it 'places this unit mid-canvas alone in its band, dependents left, dependencies right, names the hidden (D-30)' do
    expect(drawing['butterfly']).to eq('centred' => true, 'alone' => true, 'dependentsLeft' => true,
                                       'dependenciesRight' => true)
    expect(drawing['facts']).to include('300 units', '1000 edges', '40 more units and 100 edges hidden')
  end

  it 'opens a neighbourhood wider than the canvas with one whole side in view, never cropped on both (D-30)' do
    expect(drawing['crop']).to eq('oneSide' => true, 'focusMiddle' => true, 'readable' => true, 'hugeCentred' => true)
  end

  describe 'the readable zoom (D-30)' do
    %w[wide mid narrow narrowBig].each do |view|
      context "with the #{view} neighbourhood" do
        let(:readable) { drawing.dig('readable', view) }

        it 'starts centred on this unit at a zoom where every unit in view is named, never in overview' do
          expect(readable).to include('focusInView' => true, 'named' => true, 'namedInView' => true,
                                      'overview' => false)
          expect(readable['zoom']).to be >= readable['minZoom']
        end

        it 'draws edges in full, or in full only while lit past the light-renderer thresholds' do
          expect(readable).to include('edgesDetailed' => !readable['heavy'], 'litDetailed' => true,
                                      'unlitPlain' => true)
          expect(readable['litEdges']).to be_positive
        end

        it 'clamps the minimum zoom to the readable zoom, and the buttons and keys zoom within it' do
          expect(readable['minZoom']).to be >= 0.5
          expect(readable).to include('floorHeld' => true, 'keyIn' => true, 'buttonIn' => true, 'keyOut' => true)
          expect(readable['floor']).to eq(readable['minZoom'])
          expect(readable['fitted']).to be >= readable['minZoom']
        end
      end
    end

    it 'measures the narrow canvases at the narrow width' do
      expect(drawing.dig('readable', 'narrow', 'width')).to be < 400
      expect(drawing.dig('readable', 'narrowBig', 'width')).to be < 400
    end
  end

  it 'opens units at the paths Rails routes' do
    expect(drawing['url']).to eq('/woods/units/route/GET%20/users/:id/graph?depth=2')
  end

  it 'keeps dragged positions per generation and query, and forgets them on request (A-3)' do
    expect(drawing).to include('restored' => true, 'forgotten' => true)
  end

  it 'tints the units the blast radius reaches by distance and counts those drawn' do
    expect(drawing['tinted']).to include('direct' => ['n_1'], 'transitive' => ['n_2'])
    expect(drawing.dig('tinted', 'facts')).to include('a change here reaches 3 units, 2 drawn')
  end

  it "labels the edges between two units once and bundles a hub's edges outside its column (D-30)" do
    expect(drawing['routes']).to eq('labels' => ['belongs_to, has_many', '', 'code_reference ×2', ''],
                                    'trunk' => 1, 'outside' => true, 'endLabels' => true)
  end

  it 'fills the units a range report records as changed and names them in the facts' do
    expect(drawing['ranges']).to include('changed' => ['n_1'], 'direct' => ['n_2'])
    expect(drawing.dig('ranges', 'facts')).to include('1 changed and 1 affected in the report, 2 drawn')
  end

  it 'draws the loop of a self edge on the tallest, widest unit' do
    expect(drawing['loop']).to eq('height' => 56, 'wide' => true, 'refused' => false)
  end

  it 'outlines the drawn steps of a flow and the edge between them, and plays it from the first step (A-4)' do
    flow = drawing['flow']
    expect([flow['nodes'], flow['edges'], flow['current']]).to eq([flow['expected'], [flow['edge']], [flow['source']]])
    expect(flow['status']).to include('flow PostsController#create, step 1 of 3')
    expect(flow['facts']).to include('flow PostsController#create, 2 of 3 steps drawn')
    expect(flow['stopped']).to be(true)
  end

  it 'fills the units a window of commits touched, narrows to one commit and clears (A-6)' do
    timeline = drawing['timeline']
    expect(timeline).to include('shown' => true, 'window' => %w[n_0 n_1], 'one' => ['n_0'], 'cleared' => 0)
    expect(timeline['windowText']).to eq('2 commits, 2026-09-01 to 2026-10-01: 2 units drawn changed')
    expect(timeline['oneText']).to eq('bbbbbbb, 2026-10-01, two: 1 unit drawn changed')
  end

  it 'adds units to the guide context with Space and Shift+click, opens on a plain click, and clears (M7)' do
    pick = drawing['pick']
    expect(pick['events']).to eq([['model:Post'], %w[model:Post concern:Generated::Unit4], []])
    expect(pick['classes']).to eq(%w[n_0 n_4])
    expect(pick['status']).to include("added to the guide's context, 2 units selected")
    expect(pick).to include('openedOnTap' => true, 'cleared' => 0, 'offHandled' => false, 'offEvents' => 0)
  end

  it 'encodes a re-centring identifier as a query value on the full-screen page' do
    expect(drawing['recentre']).to eq('/woods/graph?centre=GET%20%2Fusers%2F%3Aid%3Fx%3D1%26y&type=route&depth=2')
  end

  it 'leaves the flowchart and the list, and says why, when the neighbourhood cannot be fetched' do
    result = GraphBrowserRun.result(failure: true)
    expect(result).to include('panelVisible' => false, 'fallbackVisible' => true, 'messageVisible' => true,
                              'error' => 'error')
    expect(result['message']).to start_with('The interactive graph could not be drawn')
  end

  it 'keeps one visible Export menu across initial fallback, enhanced, Mermaid view, and fail states' do
    states = GraphBrowserRun.export_visibility
    expect(states['initial']).to eq('total' => 1, 'inPanel' => false, 'inFallback' => true, 'visible' => true)
    expect(states['enhanced']).to eq('total' => 1, 'inPanel' => true, 'inFallback' => false, 'visible' => true)
    expect(states['mermaidView']).to eq('total' => 1, 'inPanel' => true, 'inFallback' => false, 'visible' => true)
    expect(states['failed']).to eq('total' => 1, 'inPanel' => false, 'inFallback' => true, 'visible' => true)
  end
end
