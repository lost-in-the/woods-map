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
  def result(failure: false)
    Dir.mktmpdir('woods-map-graph') do |directory|
      fixture = File.join(directory, 'graph.html')
      File.write(fixture, fixture_html)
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
  def fixture_html
    root = File.expand_path('..', __dir__)
    read = ->(path) { File.read(File.join(root, path), encoding: 'UTF-8') }
    styles = %w[tokens.css map.css].map { |name| read.call("app/assets/stylesheets/woods_map/#{name}") }.join("\n")
    cytoscape = Base64.strict_encode64(read.call('vendor/javascript/cytoscape.esm.min.mjs'))
    imports = { cytoscape: "data:text/javascript;base64,#{cytoscape}" }
    controller = read.call('app/javascript/woods_map/controllers/graph_controller.js')
                     .sub(/\Aimport[^\n]+\n/, '').sub('export default class', 'class GraphController')
    "<!doctype html><html lang=\"en\"><head><meta charset=\"utf-8\"><style>#{styles}</style>" \
      "<script type=\"importmap\">#{JSON.generate(imports: imports)}</script></head>" \
      "<body><pre id=\"result\"></pre><script type=\"module\">import cytoscape from \"cytoscape\"\n" \
      "class Controller {}\n#{controller}\n#{read.call('spec/javascript/graph_runner.js')}</script></body></html>"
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

  it 'switches fixed-frame metric lenses without changing outer geometry and keeps missing metrics unknown' do
    expect(drawing['lenses']).to include(
      'available' => %w[type pagerank churn loc], 'smallAvailable' => %w[type pagerank],
      'fixedFrame' => true, 'domStageInvariant' => true, 'typeBoundaryDashed' => true,
      'typeLensPreserved' => true, 'themeSwitched' => true, 'churnUnknownBoundaryDashed' => true,
      'locFocusUnknownNeutral' => true, 'locChangedKnownMetric' => true, 'locTimelineKnownMetric' => true,
      'sizeKeyVisible' => true, 'churnUnknown' => true, 'churnKnownZero' => true, 'clearedUnknownOnType' => true
    )
  end

  it 'renders Weight unknown styles and names source-file LOC' do
    expect(drawing.dig('lenses', 'weightStyles')).to eq(
      'knownFillDistinct' => true, 'knownBoundarySolid' => true, 'nullUnknownDashed' => true
    )
    expect(drawing.dig('lenses', 'sizeStatus')).to include('source-file nonblank LOC')
    expect(drawing.dig('lenses', 'sizeNote')).to include('source-file nonblank LOC')
  end

  it 'qualifies published-window Churn without discarding valid zeros' do
    expect(drawing.dig('lenses', 'churnZeroStatus')).to include('0 commits in published window', 'history availability')
    expect(drawing.dig('lenses', 'churnStatus')).to include('not recorded in this commit window')
    expect(drawing.dig('lenses', 'churnNote')).to include(
      'Position = layout only', 'published window', 'history availability', 'not dead code or runtime coverage'
    )
  end

  it 'enforces metric fill precedence over focus, changed and timeline cues across themes' do
    %w[churnDark churnLight].each do |theme_key|
      expect(drawing.dig('lenses', theme_key)).to include(
        'focusUsesMetricFill' => true, 'focusKeepsOutline' => true, 'knownZeroTinted' => true,
        'plainUnknownNeutral' => true, 'changedUnknownNeutral' => true,
        'timelineUnknownNeutral' => true, 'ordinaryKnownMetric' => true
      )
    end
  end

  it 'preserves non-fill changed and timeline border cues when selected across lenses and themes' do
    expect(drawing.dig('lenses', 'selectedMarkedFixedFrame')).to be(true)
    %w[dark light].each do |theme|
      %w[typeChg typeTl churnChg churnTl locChg locTl].each do |state|
        expect(drawing.dig('lenses', 'selectedMarked', theme, state)).to eq(
          'cueDistinct' => true, 'selectionPreserved' => true,
          'fillPrecedence' => true, 'geometryInvariant' => true
        )
      end
    end
  end

  it 'abbreviates long namespaces while preserving the leaf, disambiguating collisions and exposing full text' do
    expect(drawing['abbreviation']).to eq(
      'preservesLeaf' => true, 'disambiguatesCollision' => true, 'exposesFullStatus' => true,
      'globalCrossGroupUnique' => true, 'globalLockedCollisionUnique' => true
    )
  end

  it 'gives parallel, overlapping and colliding-type edges owned picker buttons with distinct names' do
    expect(drawing['edgePicking']).to include(
      'pickerShown' => true, 'buttons' => %w[p2 p1], 'selectedLit' => ['p2'],
      'closedAfterEscape' => true, 'openedByKey' => true,
      'collisionDistinctNames' => true, 'collisionDeterministicIds' => true,
      'collisionStatusesDistinct' => true, 'collisionLit' => true,
      'exclusivePressedStates' => true, 'keyboardMovedToSecond' => true,
      'lensPreservedEdge' => true, 'nodeFocusClearsEdgeState' => true
    )
    expect(drawing.dig('edgePicking', 'selectedStatus')).to include('has_many', 'Post (model)')
  end

  it 'samples actual self-loop arcs and preserves fine and coarse picker targets' do
    expect(drawing.dig('edgePicking', 'selfLoopProximity')).to eq(
      'sampledCurve' => true, 'hitsRenderedArc' => true, 'excludesOffArcChord' => true,
      'fineRejects12' => true, 'coarseHits12' => true
    )
    expect(drawing.dig('edgePicking', 'coarseCascade')).to eq(
      'finePreserved' => true, 'coarseOverridesNarrowAndClose' => true
    )
  end

  it 'focuses short, long-namespace and metadata-heavy cards within 390px bounds and restores the prior view' do
    expect(drawing['mobileFocus']).to eq(
      'boundedScale' => true, 'fitsViewport' => true, 'togglesBack' => true,
      'wideScaleFits342' => true, 'metaCardFits390WithLabels' => true,
      'pathCardFits390WithLabels' => true, 'incidentEdgesAccessible' => true,
      'returnedToPrevious' => true, 'restoredAfterSelectionChange' => true,
      'newSessionRecordsB' => true
    )
  end

  it 'leaves the flowchart and the list, and says why, when the neighbourhood cannot be fetched' do
    result = GraphBrowserRun.result(failure: true)
    expect(result).to include('panelVisible' => false, 'fallbackVisible' => true, 'messageVisible' => true,
                              'error' => 'error')
    expect(result['message']).to start_with('The interactive graph could not be drawn')
  end
end
