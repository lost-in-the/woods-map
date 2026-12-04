# frozen_string_literal: true

require 'base64'
require_relative 'browser_session'

module WoodsMap
  # A page the engine rendered, run in headless Chromium at one window size
  # with the shipped stylesheets, the vendored Stimulus and the engine's own
  # controllers (a page opened from a file cannot fetch modules beside it, so
  # each module is a data URL in the import map). Requests the page makes are
  # answered from +fetches+ (URL fragment => body). The +runner+ is a module
  # body that may await; it ends by calling report(result).
  module BrowserPage
    CONTROLLERS = %w[cliff tooltip rows tree sheet copy share palette peek card trail keys help settings display
                     disambiguation pinboard brush matrix graph].freeze

    # @param html [String] a full page from a request
    # @return [Hash] the runner's report
    def run_page(html, runner:, width: 1440, height: 900, fetches: {})
      report = BrowserSession.run(page_fixture(html, runner, fetches, width, height), viewport: [width, height])
      raise report['error'] if report.is_a?(Hash) && report['error']

      report
    end

    private

    def page_fixture(html, runner, fetches, width, height)
      body = Nokogiri::HTML(html).at_css('body')
      attributes = body.attributes.map { |name, value| %(#{name}="#{ERB::Util.html_escape(value.value)}") }.join(' ')
      "<!doctype html><html lang=\"en\" class=\"js\"><head><meta charset=\"utf-8\"><style>#{page_styles}</style>" \
        "<script type=\"importmap\">#{JSON.generate(imports: page_imports)}</script></head>" \
        "<body #{attributes}>#{unformatted(body)}<pre id=\"result\" hidden></pre>" \
        "<script type=\"module\">#{page_boot(fetches)}\n#{viewport_guard(width, height)}\n" \
        "#{runner}</script></body></html>"
    end

    # @param width [Integer] expected CSS viewport width
    # @param height [Integer] expected CSS viewport height
    # @return [String] fail before measuring a page at an unintended viewport
    # Serialize without libxml2's pretty-printing, which inserts a newline before an element
    # that opens a parent (a code row starting with a span would render one blank line low).
    def unformatted(body)
      options = Nokogiri::XML::Node::SaveOptions::AS_HTML
      body.children.map { |node| node.to_html(save_with: options) }.join
    end

    def viewport_guard(width, height)
      "if (innerWidth !== #{width} || innerHeight !== #{height} || devicePixelRatio !== 1) " \
        "throw new Error('Unexpected CSS viewport: ' + innerWidth + 'x' + innerHeight)"
    end

    def page_root = File.expand_path('../..', __dir__)

    def page_styles
      [page_fonts, *%w[tokens.css map.css].map do |name|
        File.read(File.join(page_root, 'app/assets/stylesheets/woods_map', name))
      end].join("\n")
    end

    # @return [String] shipped faces embedded so fixture metrics match the mounted engine
    def page_fonts
      css = File.read(File.join(page_root, 'app/assets/stylesheets/woods_map/fonts.css'))
      css.gsub(%r{url\(\.\./([^)]*)\)}) do
        bytes = File.binread(File.join(page_root, 'vendor/fonts', Regexp.last_match(1)))
        "url(data:font/woff2;base64,#{Base64.strict_encode64(bytes)})"
      end
    end

    def page_imports
      data = lambda do |path|
        "data:text/javascript;base64,#{Base64.strict_encode64(File.read(File.join(page_root, path)))}"
      end
      controllers = CONTROLLERS.to_h do |name|
        ["wm/#{name}", data.call("app/javascript/woods_map/controllers/#{name}_controller.js")]
      end
      controllers.merge('@hotwired/stimulus' => data.call('vendor/javascript/stimulus.js'),
                        'cytoscape' => data.call('vendor/javascript/cytoscape.esm.min.mjs'))
    end

    def page_boot(fetches)
      imports = CONTROLLERS.map { |name| "import C_#{name} from \"wm/#{name}\"" }.join("\n")
      registers = CONTROLLERS.map { |name| "application.register(#{name.to_json}, C_#{name})" }.join("\n")
      <<~JS
        import { Application } from "@hotwired/stimulus"
        #{imports}
        const answers = #{JSON.generate(fetches).gsub('</', '<\\/')}
        window.fetch = async (url) => {
          const key = Object.keys(answers).find((fragment) => String(url).includes(fragment))
          return key ? new Response(answers[key], { status: 200, headers: { "Content-Type": "text/html" } }) : new Response("", { status: 404 })
        }
        const application = Application.start()
        #{registers}
        const settle = (ms = 50) => new Promise((resolve) => setTimeout(resolve, ms))
        const report = (result) => { document.getElementById("result").textContent = JSON.stringify(result) }
        const shown = (el) => !!el && el.getClientRects().length > 0 && getComputedStyle(el).visibility !== "hidden"
        const key = (target, init) => { const event = new KeyboardEvent("keydown", { bubbles: true, cancelable: true, ...init }); target.dispatchEvent(event); return event }
        window.addEventListener("error", (event) => report({ error: String(event.message) }))
        window.addEventListener("unhandledrejection", (event) => report({ error: String(event.reason && event.reason.stack || event.reason) }))
        await document.fonts.ready
        await settle()
      JS
    end
  end
end
