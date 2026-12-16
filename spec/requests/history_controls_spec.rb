# frozen_string_literal: true

require_relative '../support/history_index'

RSpec.describe 'Unit History controls', type: :request do
  include ActiveSupport::Testing::TimeHelpers

  before do
    WoodsMap::CommitLedger.reset!
    travel_to Time.utc(2026, 10, 18, 12)
  end

  def doc
    html_response_document
  end

  describe 'when the commit table is available and populated (synthetic)' do
    let(:root) { WoodsMap::HistoryIndex.build(generations: 2, table: true) }

    before { WoodsMap.configuration.index_dir = root }
    after { FileUtils.rm_rf(root) }

    it 'keeps range, grouping, strip, row, timeline and comparison controls' do
      get '/woods/units/job/ApplicationJob/history'
      expect(response).to have_http_status(:ok)
      expect([doc.at_css('[role="group"][aria-label="Range"]'),
              doc.at_css('[role="group"][aria-label="Group commits by"]'),
              doc.at_css('svg.strip-svg')]).to all(be_present)
      expect([doc.at_css('#commits button[data-action="rows#expandAll"]')&.text,
              doc.css('#commits .tools a').map(&:text)]).to match(['expand all',
                                                                   include('timeline with what moves with it')])
      expect(doc.at_css('.ident a.btn.primary')&.text).to eq('Diff gen 1 → 2')
    end
  end

  describe 'when the commit table is available with an empty window (synthetic)' do
    let(:root) { WoodsMap::HistoryIndex.build(generations: 2, table: true) }

    before { WoodsMap.configuration.index_dir = root }
    after { FileUtils.rm_rf(root) }

    it 'keeps range recovery and snapshot comparison while omitting empty grouping, strip and timeline tools' do
      get '/woods/units/model/User/history', params: { range: '30d' }
      expect(response).to have_http_status(:ok)
      expect([doc.css('[role="group"][aria-label="Range"] a').map(&:text),
              doc.at_css('.ident a.btn.primary')&.text,
              doc.css('select#diff-from option').map(&:text)]).to eq([%w[30d 365d], 'Diff gen 1 → 2',
                                                                      ['gen 1', 'gen 2']])
      expect([doc.at_css('[role="group"][aria-label="Group commits by"]'),
              doc.at_css('svg.strip-svg'),
              doc.at_css('#commits .goto.tools')]).to eq([nil, nil, nil])
      expect(doc.at_css('#commits .empty-state').text).to include('No commits touched user.rb in 30 days')
    end
  end

  describe 'when filters narrow an available commit table to zero commits (synthetic)' do
    let(:root) { WoodsMap::HistoryIndex.build(generations: 3, table: true) }

    before { WoodsMap.configuration.index_dir = root }
    after { FileUtils.rm_rf(root) }

    it 'keeps range and author-clear recovery while omitting empty grouping and strip for an unmatched author' do
      get '/woods/units/job/ApplicationJob/history', params: { author: 'Nobody' }
      expect(response).to have_http_status(:ok)
      expect([doc.at_css('[role="group"][aria-label="Range"]'),
              doc.at_css('[role="group"][aria-label="Group commits by"]'),
              doc.at_css('svg.strip-svg')]).to match([be_present, nil, nil])
      expect(doc.css('#commits a').map(&:text)).to include('all authors')
      expect(doc.at_css('#commits .goto.tools')).to be_nil
    end

    it 'keeps filter-clear links and omits expand-all when week, span or generation matches no commits' do
      get '/woods/units/job/ApplicationJob/history', params: { week: '2026-09-28' }
      expect([doc.css('#commits .tools a').map(&:text),
              doc.at_css('#commits button[data-action="rows#expandAll"]')]).to match([include('all weeks'), nil])
      get '/woods/units/job/ApplicationJob/history', params: { span: '2026-09-20..2026-09-25' }
      expect([doc.css('#commits .tools a').map(&:text),
              doc.at_css('#commits button[data-action="rows#expandAll"]')]).to match([include('whole window'), nil])
      get '/woods/units/model/User/history', params: { by: 'generation', gen: '3' }
      expect([doc.css('#commits .tools a').map(&:text),
              doc.at_css('#commits button[data-action="rows#expandAll"]')]).to match([include('all generations'), nil])
    end
  end

  describe 'when the commit table is unavailable with multiple retained snapshots (synthetic)' do
    let(:root) { WoodsMap::HistoryIndex.build(generations: 2, table: false) }

    before { WoodsMap.configuration.index_dir = root }
    after { FileUtils.rm_rf(root) }

    it 'omits ineffective range and group controls while keeping snapshot comparison and metadata fallback' do
      get '/woods/units/model/User/history'
      expect(response).to have_http_status(:ok)
      expect([doc.at_css('[role="group"][aria-label="Range"]'),
              doc.at_css('[role="group"][aria-label="Group commits by"]'),
              doc.at_css('.ws-dock')]).to eq([nil, nil, nil])
      expect([doc.at_css('.ident a.btn.primary')&.text,
              doc.css('select#diff-from option').map(&:text),
              doc.css('select#diff-to option').map(&:text)])
        .to eq(['Diff gen 1 → 2', ['gen 1', 'gen 2'], ['gen 1', 'gen 2']])
      expect([doc.at_css('svg.strip-svg'), doc.at_css('table[aria-label="Commits"] tbody').text,
              doc.at_css('nav.rail').text])
        .to match([nil, include('initial testbed skeleton'), include('this generation has no commit table')])
    end

    it 'omits ineffective controls and keeps comparison and fallback when the commit table is unreadable' do
      File.write(File.join(root, 'payloads', 'gen-2', 'git_commits.json'), '{not-json')
      get '/woods/units/model/User/history'
      expect(response).to have_http_status(:ok)
      expect([doc.at_css('[role="group"][aria-label="Range"]'),
              doc.at_css('[role="group"][aria-label="Group commits by"]'),
              doc.at_css('.ws-dock')]).to eq([nil, nil, nil])
      expect(doc.at_css('.ident a.btn.primary')&.text).to eq('Diff gen 1 → 2')
      expect([doc.at_css('table[aria-label="Commits"] tbody').text, doc.at_css('nav.rail').text])
        .to match([include('initial testbed skeleton'), include('the commit table could not be read')])
    end

    it 'omits ineffective controls and keeps comparison and fallback when the reader is unsupported' do
      allow_any_instance_of(WoodsMap::Repository) # rubocop:disable RSpec/AnyInstance
        .to receive_messages(git_commits: nil, commit_table_state: :unsupported)
      get '/woods/units/model/User/history'
      expect(response).to have_http_status(:ok)
      expect([doc.at_css('[role="group"][aria-label="Range"]'),
              doc.at_css('[role="group"][aria-label="Group commits by"]'),
              doc.at_css('.ws-dock')]).to eq([nil, nil, nil])
      expect(doc.at_css('.ident a.btn.primary')&.text).to eq('Diff gen 1 → 2')
      expect([doc.at_css('table[aria-label="Commits"] tbody').text, doc.at_css('nav.rail').text])
        .to match([include('initial testbed skeleton'), include('this Woods has no commit table reader')])
    end
  end

  describe 'status bar expand-all shortcut hint (synthetic)' do
    let(:root) { WoodsMap::HistoryIndex.build(generations: 2, table: true) }

    before { WoodsMap.configuration.index_dir = root }
    after { FileUtils.rm_rf(root) }

    it 'shows the expand-all shortcut only when expandable commit detail rows exist' do
      get '/woods/units/job/ApplicationJob/history'
      expect(doc.at_css('.status .keys').text).to include('search', 'expand all')
      get '/woods/units/model/User/history', params: { range: '30d' }
      expect(doc.at_css('.status .keys').text).to include('search')
      expect(doc.at_css('.status .keys').text).not_to include('expand all')
    end

    it 'omits the expand-all shortcut when filters match zero commits' do
      get '/woods/units/job/ApplicationJob/history', params: { author: 'Nobody' }
      expect(doc.at_css('.status .keys').text).not_to include('expand all')
      get '/woods/units/job/ApplicationJob/history', params: { week: '2026-09-28' }
      expect(doc.at_css('.status .keys').text).not_to include('expand all')
      get '/woods/units/job/ApplicationJob/history', params: { span: '2026-09-20..2026-09-25' }
      expect(doc.at_css('.status .keys').text).not_to include('expand all')
    end

    it 'omits the expand-all shortcut for metadata.git fallback rows without expandable details' do
      fallback_root = WoodsMap::HistoryIndex.build(generations: 2, table: false)
      WoodsMap.configuration.index_dir = fallback_root
      get '/woods/units/model/User/history'
      expect(doc.css('table[aria-label="Commits"] tbody tr.sub')).to be_empty
      expect(doc.at_css('.status .keys').text).to include('search')
      expect(doc.at_css('.status .keys').text).not_to include('expand all')
    ensure
      FileUtils.rm_rf(fallback_root)
    end
  end
end
