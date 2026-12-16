# frozen_string_literal: true

require_relative '../support/action_facts_fixture'
require_relative '../support/range_report_fixture'

# The product language standard (docs/design/PRODUCT_LANGUAGE.md): rendered
# copy follows ASD-STE100 and the cognitive-access rules. Each check runs over
# the text a reader sees, across the main pages and the states that carry the
# most prose: an Impact range report on every tab, a Passage with warnings,
# the refusal and rate-limit pages and the missing-index state. A check that
# reads a selector also asserts the selector matched, so it can never pass on
# an empty page.
RSpec.describe 'Product language', type: :request do
  include ActionFactsFixture
  include RangeReportFixture

  # Visible text: no script, style, template or attribute, and for the
  # backtick and jargon checks no code (code, pre, the code view, diffs).
  def visible_text(document, without_code: false)
    copy = document.dup
    copy.css('script, style, template').each(&:remove)
    copy.css('code, pre, kbd, .cv, .difft, .iv').each(&:remove) if without_code
    copy.xpath('//body//text()').map(&:text).join(' ').gsub(/\s+/, ' ')
  end

  def words(node)
    node.text.split(/\s+/).reject(&:empty?).size
  end

  def collect(path, found, **request)
    get(path, **request)
    found[path] = response.parsed_body
  end

  def widget_model
    { 'identifier' => 'Widget', 'type' => 'model', 'file_path' => 'app/models/widget.rb', 'dependencies' => [],
      'metadata' => { 'column_names' => %w[id name], 'attribute_writers' => %w[id name] } }
  end

  def serve_passage_with_warnings
    entry = action_entry(renders: [{ 'template' => 'widgets/show' }])
    entry['params'] = [{ 'key' => 'widget', 'permitted' => true, 'via' => 'widget_params', 'method' => 'show' }]
    owner = action_owner(facts: { 'show' => entry })
    owner['metadata']['permitted_params'] = { 'widget_params' => { 'model' => 'widget',
                                                                   'permitted' => %w[name nickname] } }
    page = action_template(ivars: ['@preferences'])
    page['metadata']['partial_renders'] = [{ 'partial' => 'widgets/card', 'target' => 'widgets/_card.html.erb',
                                             'locals' => %w[widget size], 'dynamic_locals' => false, 'line' => 3 }]
    page['dependencies'] = [{ 'via' => 'render', 'target' => 'widgets/_card.html.erb' }]
    card = action_template(identifier: 'widgets/_card.html.erb')
    card['metadata'].merge!('locals_read' => ['widget'], 'locals_read_dynamic' => false, 'partial_renders' => [])
    serve_units([owner, page, card, widget_model])
  end

  def serve_units(units)
    repository = action_repository(units)
    allow(repository).to receive_messages(generation_number: 91, manifest: { 'total_units' => units.size },
                                          generation_key: ['synthetic-language', 91], file_owner: nil,
                                          generation_facts: { 'generation' => 91 }, file_map: {},
                                          build_comparison: Woods::BuildIdentity.compare({}),
                                          freshness: { 'state' => 'unknown' }, flow_failures: [])
    allow(WoodsMap::Repository).to receive(:open).and_yield(repository)
  end

  let(:main_pages) do
    %w[/woods /woods/units /woods/units/model/User /woods/units/model/User/schema /woods/units/model/User/lifecycle
       /woods/units/model/User/graph /woods/units/model/User/history /woods/units/controller/UsersController/passage
       /woods/units/controller/UsersController/lifecycle /woods/units/controller/UsersController/routes
       /woods/impact /woods/impact?focus=User /woods/landscape /woods/landscape?tab=containers /woods/graph
       /woods/erd /woods/history /woods/trail /woods/guidelines /woods/impact?focus=User&lens=risks
       /woods/impact?focus=User&lens=flows /woods/impact?focus=User&lens=tests /woods/impact?focus=User&lens=unknown
       /woods/graph?centre=User&type=model /woods/trail?entry=UsersController%23show]
  end

  let(:range_lenses) { %w[overview changed risks flows tests unknown] }
  let(:ceilings) do
    { '.alert-row-title' => 16, '.alert-row-meta' => 22, '.empty-state .lead' => 22, '.banner .txt' => 25 }
  end

  let(:documents) do
    found = {}
    main_pages.each { |path| collect(path, found) }
    stub_range_report
    range_lenses.each { |lens| collect("/woods/impact?from=gen:1&to=now&lens=#{lens}", found) }
    collect('/woods?refused', found, env: { 'REMOTE_ADDR' => '203.0.113.9' })
    serve_passage_with_warnings
    collect('/woods/units/controller/WidgetsController/passage?action_name=show', found)
    found
  end

  it 'keeps ticket codes, raw enums and storage internals out of the visible text' do
    leak = /\b(?:[WEBD]-\d+|woods#\d+|not_computed|retained_payloads|snapshot_binding_unavailable|
              flow_index_unavailable)\b|PublishedIndex|graph_analysis\.json/x
    leaks = documents.transform_values { |doc| visible_text(doc).scan(leak).uniq }.reject { |_, hits| hits.empty? }
    expect(leaks).to eq({})
  end

  it 'names schema, graph and trail facts in plain words, never by rule code or index field' do
    raw = /\bR-\d+\b|graph_analysis|code_reference|job_enqueue|foreign_keys/
    pages = %w[/woods/erd /woods/graph?centre=User&type=model /woods/trail?entry=UsersController%23show]
    leaks = documents.slice(*pages).transform_values { |doc| visible_text(doc, without_code: true).scan(raw).uniq }
    expect(leaks.keys).to match_array(pages)
    expect(leaks.reject { |_, hits| hits.empty? }).to eq({})
  end

  it 'uses one product word for each place and control, never its retired name' do
    retired = /\bERD\b|\bchunks?\b|\bPassage\b|fan-in|blast radius|graph page|C4 dynamic|\(no namespace\)|
               widely\ used|Most\ connected\ hubs/ix
    plural_bugs = /\b1 (?:commits|lanes|steps)\b/
    leaks = documents.except('/woods/guidelines').transform_values do |doc|
      text = visible_text(doc, without_code: true)
      (text.scan(retired) + text.scan(plural_bugs)).uniq
    end
    expect(leaks.reject { |_, hits| hits.empty? }).to eq({})
  end

  it 'names Schema, Request flow, Change reach, Structure, Runtime and key units where a reader meets them' do
    seen = { '/woods' => 'Schema', '/woods/units/controller/UsersController/passage' => 'Request flow',
             '/woods/graph?centre=User&type=model' => 'Change reach', '/woods/erd' => 'Tables in this group',
             '/woods/landscape' => 'Structure', '/woods/landscape?tab=containers' => 'Runtime',
             '/woods/impact?from=gen:1&to=now&lens=overview' => 'Key unit' }
    expect(seen.reject { |path, word| visible_text(documents.fetch(path)).include?(word) }).to eq({})
  end

  it 'never shows raw Markdown backticks outside code' do
    leaks = documents.transform_values { |doc| visible_text(doc, without_code: true).scan(/`[^`]+`/).uniq }
                     .reject { |_, hits| hits.empty? }
    expect(leaks).to eq({})
  end

  it 'states what is true: no double negatives, passive modals or retired jargon' do
    phrases = ['not a conclusive zero', 'cannot be told from', 'no flag can be raised', 'would have been',
               'could not have been', 'retained payload', 'witness path', 'make a comparison',
               'perform an extraction', 'pre-change mode']
    banned = Regexp.union(Regexp.union(phrases.map { |phrase| /#{Regexp.escape(phrase)}/i }), /\bivars?\b/i)
    leaks = documents.transform_values { |doc| visible_text(doc, without_code: true).scan(banned).uniq }
                     .reject { |_, hits| hits.empty? }
    expect(leaks).to eq({})
  end

  it 'keeps warnings, leads and banners free of semicolons and within the word ceilings' do
    nodes = documents.flat_map do |path, doc|
      ceilings.flat_map { |selector, ceiling| doc.css(selector).map { |node| [path, selector, ceiling, node] } }
    end
    problems = nodes.select { |_, _, ceiling, node| node.text.include?(';') || words(node) > ceiling }
    expect(problems.map { |path, selector, _, node| [path, selector, node.text.strip] }).to eq([])
    expect(nodes.pluck(1).uniq).to include('.alert-row-title', '.alert-row-meta', '.empty-state .lead')
  end

  it 'renders the Passage warnings as alert rows with an action' do
    rows = documents['/woods/units/controller/WidgetsController/passage?action_name=show'].css('.alert-row')
    expect(rows.size).to be >= 2
    expect(rows.map { |row| row.css('.alert-row-title').text }.join(' ')).to include('nickname', 'size')
  end

  it 'opens the Impact overview queue with a status chip and a plain reason per row' do
    queue = documents['/woods/impact?from=gen:1&to=now&lens=overview'].css('.review-queue .alert-row')
    expect(queue).not_to be_empty
    expect(queue.first.css('.status-chip')).not_to be_empty
    expect(queue.first.css('.alert-row-meta').text).not_to include('graph_analysis', 'hubs,')
  end
end
