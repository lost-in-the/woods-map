# frozen_string_literal: true

require 'ipaddr'
require 'json'
require 'uri'
require_relative 'store'

module WoodsMapDevNotes
  # Validates client IP ranges and same-origin write headers for the dev overlay.
  class RequestGuard
    DEFAULT_ALLOWED_CIDRS = %w[127.0.0.1/32 ::1/128 100.64.0.0/10 fd7a:115c:a1e0::/48].freeze

    def initialize(allowed_cidrs = DEFAULT_ALLOWED_CIDRS)
      @allowed_cidrs = Array(allowed_cidrs).map { |cidr| IPAddr.new(cidr.to_s) }
    end

    def allowed_client?(env)
      raw = env['REMOTE_ADDR'].to_s.sub(/\A::ffff:/i, '')
      return true if raw.empty?

      ip = IPAddr.new(raw)
      @allowed_cidrs.any? { |cidr| cidr.include?(ip) }
    rescue IPAddr::InvalidAddressError
      false
    end

    def valid_write?(env)
      return false unless env['HTTP_X_DEV_NOTES'] == '1'

      site = env['HTTP_SEC_FETCH_SITE'].to_s
      return false unless site.empty? || %w[same-origin none].include?(site)

      origin = env['HTTP_ORIGIN'].to_s
      origin.empty? || same_origin?(env, origin)
    end

    private

    def same_origin?(env, origin)
      parsed = URI.parse(origin)
      default_port = parsed.port.nil? || [80, 443].include?(parsed.port)
      origin_host = default_port ? parsed.host : "#{parsed.host}:#{parsed.port}"
      origin_host == env['HTTP_HOST'].to_s
    rescue URI::InvalidURIError
      false
    end
  end

  # Developer-only Rack middleware that injects a tiny click-to-note overlay
  # and appends notes directly to a local Markdown checklist (tmp/ui-notes.md).
  #
  # Release-isolation guarantees:
  # - Lives strictly under script/dev_notes/ (excluded from woods-map.gemspec).
  # - Never required or registered by WoodsMap::Engine or lib/woods_map/.
  # - Hard no-op whenever Rails.env.production? is true.
  class Middleware
    PREFIX = '/__dev_notes'
    ASSETS_DIR = __dir__

    def initialize(app, file: Store::DEFAULT_FILE, allowed_cidrs: RequestGuard::DEFAULT_ALLOWED_CIDRS,
                   annotate_views: true)
      @app = app
      @store = Store.new(path: file)
      @guard = RequestGuard.new(allowed_cidrs)
      enable_view_annotations! if annotate_views && !production?
    end

    def call(env)
      return @app.call(env) if production?

      path = env['PATH_INFO'].to_s
      return handle_internal(env, path) if path.start_with?(PREFIX)

      status, headers, body = @app.call(env)
      return [status, headers, body] unless injectable?(env, status, headers)

      inject_overlay(status, headers, body)
    end

    private

    def production?
      defined?(Rails) && Rails.respond_to?(:env) && Rails.env.production?
    end

    def enable_view_annotations!
      [
        defined?(ActionView::Base) ? ActionView::Base : nil,
        defined?(ActionView::Template) ? ActionView::Template : nil
      ].compact.each do |klass|
        klass.annotate_rendered_view_with_filenames = true if klass.respond_to?(:annotate_rendered_view_with_filenames=)
      end
    end

    def handle_internal(env, path)
      return json_response(403, error: 'Forbidden client address') unless @guard.allowed_client?(env)

      case [env['REQUEST_METHOD'], path]
      when ['GET', "#{PREFIX}/overlay.js"]  then asset_response('overlay.js', 'application/javascript; charset=utf-8')
      when ['GET', "#{PREFIX}/overlay.css"] then asset_response('overlay.css', 'text/css; charset=utf-8')
      when ['GET', "#{PREFIX}/notes"]       then json_response(200, file: @store.path, notes: @store.list)
      when ['POST', "#{PREFIX}/notes"]      then create_note(env)
      when ['DELETE', "#{PREFIX}/notes"]    then clear_notes(env)
      else handle_delete_one(env, path)
      end
    end

    def create_note(env)
      return json_response(403, error: 'Cross-origin request rejected') unless @guard.valid_write?(env)

      payload = JSON.parse(env['rack.input'].read.to_s)
      return json_response(422, error: 'Note text is required') if payload['note'].to_s.strip.empty?

      json_response(201, file: @store.path, note: @store.append(payload))
    rescue JSON::ParserError
      json_response(400, error: 'Invalid JSON body')
    end

    def clear_notes(env)
      return json_response(403, error: 'Cross-origin request rejected') unless @guard.valid_write?(env)

      scope = query_param(env['QUERY_STRING'], 'scope') || 'done'
      @store.clear(scope: scope)
      json_response(200, file: @store.path, notes: @store.list)
    end

    def handle_delete_one(env, path)
      match = %r{\A#{PREFIX}/notes/(\d+)\z}.match(path)
      return json_response(404, error: 'Not found') unless env['REQUEST_METHOD'] == 'DELETE' && match
      return json_response(403, error: 'Cross-origin request rejected') unless @guard.valid_write?(env)

      @store.delete(match[1])
      json_response(200, file: @store.path, notes: @store.list)
    end

    def injectable?(env, status, headers)
      return false unless status == 200 && @guard.allowed_client?(env)
      return false if env['HTTP_X_DEV_NOTES_SKIP'] == '1'

      find_header(headers, 'content-type').to_s.include?('text/html')
    end

    def inject_overlay(status, headers, body)
      html = +''
      body.each { |chunk| html << chunk }
      body.close if body.respond_to?(:close)
      return [status, headers, [html]] unless html.include?('</body>')

      patched = html.sub('</body>', %(<script src="#{PREFIX}/overlay.js" defer></script>\n</body>))
      [status, amend_headers(headers, patched.bytesize), [patched]]
    end

    def amend_headers(headers, bytesize)
      updated = headers.dup
      delete_header(updated, 'content-length')
      updated['content-length'] = bytesize.to_s
      csp_key = header_key(updated, 'content-security-policy')
      updated[csp_key] = amend_csp(updated[csp_key]) if csp_key
      updated
    end

    def amend_csp(policy)
      policy.to_s.split(';').map(&:strip).reject(&:empty?).map do |directive|
        if directive.match?(/\A(script-src|style-src|connect-src)\b/) && !directive.match?(/'self'/)
          "#{directive} 'self'"
        else
          directive
        end
      end.join('; ')
    end

    def asset_response(filename, content_type)
      content = File.read(File.join(ASSETS_DIR, filename))
      [200, { 'content-type' => content_type, 'cache-control' => 'no-store',
              'content-length' => content.bytesize.to_s }, [content]]
    end

    def json_response(status, data)
      body = JSON.generate(data)
      [status, { 'content-type' => 'application/json; charset=utf-8', 'cache-control' => 'no-store',
                 'content-length' => body.bytesize.to_s }, [body]]
    end

    def find_header(headers, name)
      key = header_key(headers, name)
      key ? headers[key] : nil
    end

    def header_key(headers, name)
      headers.keys.find { |k| k.downcase == name }
    end

    def delete_header(headers, name)
      key = header_key(headers, name)
      headers.delete(key) if key
    end

    def query_param(query, name)
      URI.decode_www_form(query.to_s).assoc(name)&.last
    rescue ArgumentError
      nil
    end
  end
end
