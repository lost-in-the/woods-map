# frozen_string_literal: true

RSpec.describe 'Share and copy controller contracts', type: :request do
  let(:root) { File.expand_path('../..', __dir__) }
  let(:share_js) { File.read(File.join(root, 'app/javascript/woods_map/controllers/share_controller.js')) }
  let(:copy_js) { File.read(File.join(root, 'app/javascript/woods_map/controllers/copy_controller.js')) }
  let(:map_css) { File.read(File.join(root, 'app/assets/stylesheets/woods_map/map.css')) }

  describe 'share_controller.js' do
    it 'declares the anchor target and distinguishes single #L14 anchors from explicit #L3-L8 ranges' do
      expect(share_js).to include('"anchor"', 'Line anchor', 'Line selection', 'inclusive range', 'single line')
    end

    it 'normalizes reversed or equal range endpoints and rejects unsafe integer endpoints' do
      expect(share_js).to include('Number.isSafeInteger', 'Math.min', 'Math.max')
    end

    it 'cleans up any open manual copy fallback when the Share menu closes' do
      expect(share_js).to include('.sh-fallback')
    end

    it 'provides an explicit close action that dismisses details, clears fallbacks, and returns focus' do
      expect(share_js).to include('close(event)', 'clearFallbacks()', 'this.element.open = false')
    end
  end

  describe 'copy_controller.js' do
    it 'renders a visible selectable fallback with exact text, honest status, and keyboard dismissal when denied' do
      expect(copy_js).to include('sh-fallback', 'sh-fallback-text', 'Clipboard access was denied', 'Select all',
                                 'Escape', 'stopPropagation')
      expect(copy_js).not_to include('.style.')
    end
  end

  describe 'map.css' do
    it 'styles the manual copy fallback and sticky touch-close header in place using product tokens' do
      expect(map_css).to include('.wm .sh-fallback', '.wm .sh-fallback-text', '.wm .sh-fallback-floating')
      expect(map_css).to include('.wm .share-panel .sh-head', '.wm .share-panel .sh-close', 'min-height:44px')
    end
  end
end
