# frozen_string_literal: true

require 'open3'
require 'tmpdir'

# Without JavaScript every destination and the search stay reachable at
# every width. Found by the end-to-end sweep: a phone reader once had no way
# to Units, Graph, Schema, Impact or search without a script. The shell is plain
# links and native disclosures now: the activity rail from 640 up, the
# bottom nav and its More disclosure below. The shell the engine renders,
# with the shipped CSS, in a real browser at each width.
RSpec.describe 'The shell without JavaScript', type: :request do
  let(:destinations) { %w[Home Units Landscape Graph Schema Impact History Trail] }

  it 'keeps every destination and the search reachable at every width' do
    skip 'Set WOODS_MAP_BROWSER to run the Chromium DOM/CSS regression' unless ENV['WOODS_MAP_BROWSER']

    get '/woods/units/model/User'
    document = html_response_document
    shell = %w[nav.activity-rail header.bar nav.bottom-nav].map { |css| document.at_css(css).to_html }.join
    results = [1440, 960, 640, 390].index_with { |width| bar_result(shell, width) }
    results.each do |width, result|
      expect(result).to include('search' => true, 'overflow' => false), "at #{width}: #{result}"
      expect(result['nav']).to include(*destinations), "at #{width}: #{result}"
    end
  end

  def bar_result(shell, width)
    Dir.mktmpdir('woods-map-no-js-bar') do |directory|
      fixture = File.join(directory, 'bar.html')
      File.write(fixture, bar_fixture(shell, width))
      output, _error, status = Open3.capture3(
        ENV.fetch('WOODS_MAP_BROWSER'), '--headless', '--disable-gpu', '--disable-background-networking',
        '--no-first-run', "--user-data-dir=#{File.join(directory, 'profile')}", '--dump-dom', "file://#{fixture}"
      )
      result = Nokogiri::HTML(output).at_css('#result')
      raise 'Browser regression did not produce results' unless status.success? && result && !result.text.empty?

      JSON.parse(result.text)
    end
  end

  def bar_fixture(shell, width)
    style_root = File.expand_path('../app/assets/stylesheets/woods_map', __dir__)
    styles = %w[tokens.css map.css].map { |name| File.read(File.join(style_root, name)) }.join("\n")
    probe = <<~JS
      const shown = (el) => !!el && el.getClientRects().length > 0 && getComputedStyle(el).visibility !== 'hidden'
      document.querySelectorAll('details.more-nav').forEach((more) => { more.open = true })
      const input = document.querySelector('header.bar input.q')
      input.focus()
      document.getElementById('result').textContent = JSON.stringify({
        nav: [...document.querySelectorAll('nav.activity-rail a, nav.bottom-nav a')].filter(shown).map((a) => a.textContent.trim()),
        search: shown(input) && document.activeElement === input && input.getBoundingClientRect().width > 60,
        overflow: document.body.scrollWidth > #{width}
      })
    JS
    "<!doctype html><html lang=\"en\" class=\"no-js\"><head><style>#{styles}</style></head>" \
      "<body class=\"wm page\" data-theme=\"dark\" style=\"width:#{width}px\">#{shell}<pre id=\"result\"></pre>" \
      "<script>#{probe}</script></body></html>"
  end
end
