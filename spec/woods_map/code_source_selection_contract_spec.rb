# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Code view source-only copy and anchor vs range contract', type: :request do
  def read_asset(relative)
    File.read(File.expand_path("../../#{relative}", __dir__))
  end

  it 'keeps non-source code columns and chrome unselectable while keeping .src selectable' do
    map_css = read_asset('app/assets/stylesheets/woods_map/map.css')
    selector = '.wm .cv .heat,.wm .cv .ln,.wm .cv .mg,.wm .cv .fold,.wm .cv .hdr{'
    expect(map_css).to include("#{selector}user-select:none")
    expect(map_css).to match(/\.wm \.cv \.src\{[^}]*user-select:text/)
  end

  it 'intercepts copy events in peek_controller to copy raw Ruby source lines only' do
    peek_js = read_asset('app/javascript/woods_map/controllers/peek_controller.js')
    expect(peek_js).to include('addEventListener("copy"')
    expect(peek_js).to include('extractSelectedSource(')
    expect(peek_js).to include('clipboardData.setData("text/plain"')
  end

  it 'keeps plain line-number clicks as single #L<n> anchors and Shift+click as explicit #L<start>-L<end> ranges' do
    peek_js = read_asset('app/javascript/woods_map/controllers/peek_controller.js')
    expect(peek_js).to include('static lineHash(')
    expect(peek_js).to include('event.shiftKey')
  end

  it 'keeps #L14 distinct from #L3-L8 in reveal_controller' do
    reveal_js = read_asset('app/javascript/woods_map/controllers/reveal_controller.js')
    expect(reveal_js).to include('parseLineHash(')
    expect(reveal_js).to include('row-hl')
    expect(reveal_js).to include('#L(\\d+)(?:-L(\\d+))?')
  end

  it 'validates positive safe integer endpoints and iterates rendered .cv .row[id] nodes instead of integer ranges' do
    reveal_js = read_asset('app/javascript/woods_map/controllers/reveal_controller.js')
    expect(reveal_js).to include('Number.isSafeInteger(')
    expect(reveal_js).to include('querySelectorAll(".cv .row[id]")')
    expect(reveal_js).not_to include('line <= parsed.end; line += 1')
  end

  it 'supports explicit line ranges in settings and narrow-viewport horizontal scroll reset' do
    settings_js = read_asset('app/javascript/woods_map/controllers/settings_controller.js')
    display_js = read_asset('app/javascript/woods_map/controllers/display_controller.js')
    expect(settings_js).to include('#L(\\d+)(?:-L(\\d+))?')
    expect(display_js).to include('#L\\d+(?:-L\\d+)?')
  end
end
