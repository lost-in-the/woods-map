# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'rack/mock'
require 'tmpdir'
require_relative '../../script/dev_notes/middleware'

RSpec.describe WoodsMapDevNotes do
  describe 'release isolation' do
    let(:repo_root) { File.expand_path('../..', __dir__) }

    it 'excludes all dev_notes and script files from woods-map.gemspec' do
      spec = Gem::Specification.load(File.join(repo_root, 'woods-map.gemspec'))
      expect(spec.files.grep(/dev_notes/)).to be_empty
      expect(spec.files.grep(%r{\Ascript/})).to be_empty
    end

    it 'is never referenced from packaged runtime code under lib/, app/, or config/' do
      runtime_files = Dir[
        File.join(repo_root, 'lib/**/*'),
        File.join(repo_root, 'app/**/*'),
        File.join(repo_root, 'config/**/*')
      ].select { |f| File.file?(f) }

      leaks = runtime_files.select { |f| File.read(f).match?(/WoodsMapDevNotes|dev_notes/) }
      expect(leaks).to be_empty
    end
  end

  describe WoodsMapDevNotes::Store do
    subject(:store) { described_class.new(path: notes_file) }

    let(:tmp_dir) { Dir.mktmpdir }
    let(:notes_file) { File.join(tmp_dir, 'ui-notes.md') }
    let(:sample_payload) do
      {
        'path' => '/woods/landscape', 'viewport' => '1440x900', 'theme' => 'dark',
        'note' => 'Group by inset is off', 'selector' => '.view-toolbar > .struct-toolbar',
        'partial' => 'app/views/woods_map/landscape/components.html.erb',
        'rect' => { 'x' => 48, 'y' => 120, 'w' => 1344, 'h' => 40 },
        'styles' => { 'padding' => '0px 24px' }, 'text' => 'Group by: Component'
      }
    end

    after { FileUtils.rm_rf(tmp_dir) }

    it 'appends structured markdown checkboxes and reads them back' do
      first = store.append(sample_payload)

      expect(first['id']).to eq(1)
      expect(store.list.first).to include('id' => 1, 'done' => false, 'note' => 'Group by inset is off')
      expect(File.read(notes_file)).to include('Context (untrusted page text)')
    end

    it 'increments ids, deletes single entries, and clears only checked items' do
      store.append('path' => '/woods/', 'note' => 'First note')
      store.append('path' => '/woods/units', 'note' => 'Second note')
      File.write(notes_file, File.read(notes_file).sub('- [ ] **#1**', '- [x] **#1**'))

      store.clear(scope: 'done')
      expect(store.list.pluck('id')).to eq([2])

      store.delete(2)
      expect(store.list).to be_empty
    end
  end

  describe WoodsMapDevNotes::Middleware do
    let(:tmp_dir) { Dir.mktmpdir }
    let(:notes_file) { File.join(tmp_dir, 'ui-notes.md') }
    let(:assets_src) { 'http://127.0.0.1:4680/woods/assets/abc/' }
    let(:request) do
      csp = "default-src 'none'; script-src #{assets_src}; style-src #{assets_src}; connect-src 'self'"
      app = lambda do |_env|
        [200, { 'content-type' => 'text/html; charset=utf-8', 'content-security-policy' => csp },
         ['<html><body><main>Hi</main></body></html>']]
      end
      Rack::MockRequest.new(described_class.new(app, file: notes_file, annotate_views: false))
    end

    after { FileUtils.rm_rf(tmp_dir) }

    it 'injects the overlay script and amends CSP without unsafe-inline' do
      res = request.get('/woods/', 'REMOTE_ADDR' => '127.0.0.1')

      expect(res.status).to eq(200)
      expect(res.body).to include('<script src="/__dev_notes/overlay.js" defer></script>')
      expect(res.headers['content-security-policy']).to include("script-src #{assets_src} 'self'")
      expect(res.headers['content-security-policy']).not_to include('unsafe-inline')
    end

    it 'serves overlay assets and accepts same-origin notes over Tailscale' do
      js = request.get('/__dev_notes/overlay.js', 'REMOTE_ADDR' => '100.86.194.104')
      post_env = {
        'REMOTE_ADDR' => '100.86.194.104', 'HTTP_HOST' => '100.86.194.104:4680',
        'HTTP_ORIGIN' => 'http://100.86.194.104:4680', 'HTTP_X_DEV_NOTES' => '1',
        input: JSON.generate(path: '/woods/', note: 'Tighten gap')
      }
      res = request.post('/__dev_notes/notes', post_env)

      expect(js.status).to eq(200)
      expect(res.status).to eq(201)
      expect(File.read(notes_file)).to include('Tighten gap')
    end

    it 'rejects missing custom header, cross-origin posts, and public client IPs' do
      no_header = request.post('/__dev_notes/notes', 'REMOTE_ADDR' => '127.0.0.1', input: '{"note":"hi"}')
      cross_env = {
        'REMOTE_ADDR' => '127.0.0.1', 'HTTP_HOST' => '127.0.0.1:4680',
        'HTTP_ORIGIN' => 'https://evil.example', 'HTTP_X_DEV_NOTES' => '1', input: '{"note":"hi"}'
      }
      cross = request.post('/__dev_notes/notes', cross_env)
      public_ip = request.get('/__dev_notes/notes', 'REMOTE_ADDR' => '203.0.113.5')

      expect([no_header.status, cross.status, public_ip.status]).to eq([403, 403, 403])
    end

    it 'acts as a complete no-op when Rails.env.production? is true' do
      allow(Rails).to receive(:env).and_return(ActiveSupport::StringInquirer.new('production'))

      html = request.get('/woods/', 'REMOTE_ADDR' => '127.0.0.1')
      internal = request.get('/__dev_notes/overlay.js', 'REMOTE_ADDR' => '127.0.0.1')

      expect(html.body).not_to include('/__dev_notes/overlay.js')
      expect(internal.body).to include('<main>Hi</main>')
    end
  end
end
