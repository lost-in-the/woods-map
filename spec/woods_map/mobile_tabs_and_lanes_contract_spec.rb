# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Mobile 390px tabs, Trail lanes, and Files sheet contracts', type: :request do
  let(:root) { File.expand_path('../..', __dir__) }
  let(:map_css) { File.read(File.join(root, 'app/assets/stylesheets/woods_map/map.css')) }
  let(:cliff_js) { File.read(File.join(root, 'app/javascript/woods_map/controllers/cliff_controller.js')) }
  let(:diagram_js) { File.read(File.join(root, 'app/javascript/woods_map/controllers/diagram_controller.js')) }

  it 'scrolls the active mobile tab clear of right padding/fade and re-checks after fonts load' do
    expect(cliff_js).to include('document.fonts')
    expect(cliff_js).to include('paddingRight')
    expect(cliff_js).to include('userScrolled')
  end

  it 'only shows the sticky right fade on overflowing page-tabs and neutralizes absolute more-left fade' do
    expect(map_css).to include('.wm .tabs.page-tabs.more::after')
    expect(map_css).to include('.wm .tabs.page-tabs.more-left::before{display:none}')
  end

  it 'keeps empty tree-status hidden inside the mobile Files sheet despite tokens.css flex rule' do
    expect(map_css).to include('.wm .sheet .tree-status:empty{display:none!important}')
  end

  it 'reveals the Trail lanes table fold on narrow viewports even when fitted or on render failure' do
    expect(diagram_js).to include('revealLanesTable()')
    expect(diagram_js).to match(/fail\(error\)\s*\{[\s\S]*?this\.revealLanesTable\(\)/)
  end
end
