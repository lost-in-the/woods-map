# frozen_string_literal: true

require 'pathname'

module WoodsMap
  # Host-facing settings. Every value has a default that works for a
  # development mount on loopback; staging needs {#token} and usually
  # {#authorize}.
  class Configuration
    # @return [Pathname, String] the Woods index root (holds generation.json).
    #   Defaults to `Rails.root/tmp/woods` when Rails is loaded.
    attr_accessor :index_dir

    # @return [String, nil] bearer token. Required for any request that does
    #   not arrive from a loopback address. Browsers exchange it once for a
    #   signed cookie at the session route.
    attr_accessor :token

    # @return [Proc, nil] host gate called with the Rack request; a falsy
    #   result refuses the request with 403 before any credential check. When
    #   no token or basic_auth is configured (and require_token is false), a
    #   truthy result admits non-loopback requests without a second static token.
    attr_accessor :authorize

    # @return [String, Hash, Array<String>, nil] HTTP Basic credentials
    #   (`"user:password"`, `{ username:, password: }`, or `["user", "pass"]`).
    #   Defaults to `WOODS_MAP_BASIC_AUTH`. Useful when a browser password
    #   manager or `curl -u` is simpler than token exchange.
    attr_accessor :basic_auth

    # @return [Array<String>] trusted IP/CIDR ranges (e.g. `["100.64.0.0/10"]`
    #   for Tailscale or Docker bridges) allowed without a token when paired
    #   with a trusted Host (`allowed_origins`). Defaults to comma-separated
    #   `WOODS_MAP_ALLOWED_CIDRS`.
    attr_accessor :allowed_cidrs

    # @return [Numeric, ActiveSupport::Duration, nil] signed session cookie
    #   lifetime in seconds for token sign-in (default 14 days). Set to `nil`
    #   for a browser-session cookie.
    attr_accessor :session_ttl

    # @return [Boolean] refuse unauthenticated loopback requests too, and
    #   require a token even when {#authorize} or {#basic_auth} is set. Off by
    #   default so a development mount needs no token.
    attr_accessor :require_token

    # @return [Boolean] enable the RubyLLM guide panel (M7). Off by default.
    #   It also needs Ruby 3.2 and `ruby_llm` in the host bundle; below that
    #   the bar shows a disabled Guide button and a one-line notice.
    attr_accessor :guide_enabled

    # @return [Hash] keywords for `RubyLLM.chat` (`model:`, `provider:`, ...).
    #   Empty uses RubyLLM's configured default model; the map names none (F-4).
    attr_accessor :guide_chat_options

    # @return [Array<String>, nil] the stdio command that starts the Woods
    #   Index MCP server (D-7). Nil runs `bundle exec woods-mcp <index_dir>`.
    attr_accessor :guide_mcp_command

    # @return [String, nil] a deployed `woods-mcp-http` endpoint to use
    #   instead of stdio, with {#guide_mcp_token} as its bearer.
    attr_accessor :guide_mcp_url

    # @return [String, nil] bearer token for {#guide_mcp_url}
    attr_accessor :guide_mcp_token

    # @return [Integer] Index MCP servers the guide keeps alive in this
    #   process at most, shared by answers one at a time (D-7). 0 starts one
    #   per answer and stops it when the answer ends.
    attr_accessor :guide_mcp_servers

    # @return [Numeric] seconds an idle Index MCP server is kept
    attr_accessor :guide_mcp_idle_seconds

    # @return [Numeric] seconds an answer waits for a free server when all
    #   {#guide_mcp_servers} are busy
    attr_accessor :guide_mcp_wait_seconds

    # @return [Numeric] seconds of quiet after which an answer's event stream
    #   gets an SSE comment line, so proxies and CDNs do not time it out
    #   (DEPLOYMENT.md §8). 0 sends none.
    attr_accessor :guide_heartbeat_seconds

    # @return [Integer, nil] maximum concurrent SSE guide streams in this
    #   process, protecting host Puma thread pools from starvation (#202).
    #   Nil or 0 disables the cap.
    attr_accessor :guide_max_concurrent_streams

    # @return [Integer] tokens one browser session may spend, all answers together
    attr_accessor :guide_token_budget

    # @return [Integer] tool calls one answer may make (the visible "n of 12")
    attr_accessor :guide_tool_calls

    # @return [Integer] model turns one answer may take
    attr_accessor :guide_turns

    # @return [Numeric] seconds one answer may run before it is stopped
    attr_accessor :guide_seconds

    # @return [Pathname, String, nil] where conversations are written; nil
    #   is `<index_dir>/explorer/chats`, outside every payload
    attr_accessor :guide_chats_dir

    # @return [Proc, nil] builds the chat for one answer; called with no
    #   arguments. Nil builds `WoodsMap::Guide::Agent.chat(**guide_chat_options)`.
    #   Specs and hosts with their own backend pass one.
    attr_accessor :guide_chat_factory

    # @return [String] cookie name holding the exchanged token digest.
    attr_accessor :cookie_name

    # @return [String, nil] the application's name on the Landscape page and its
    #   exports. The index does not record one; "Application" when unset.
    attr_accessor :system_name

    # @return [Array<Hash>] the people around the system on the Landscape page
    #   (C4 level 1): each `{ name:, description:, uses: }`, declared by the host
    #   because no index can know them. Empty by default.
    attr_accessor :landscape_actors
    # @return [Proc, false, nil] the engine's Content-Security-Policy. Nil
    #   (the default) sends the engine's own strict policy on every engine
    #   response; a callable receives that policy (an
    #   `ActionDispatch::ContentSecurityPolicy`) and the request to amend it,
    #   for example with a `report_uri`; false sends no engine header, so the
    #   host's own policy middleware applies instead. See docs/DEPLOYMENT.md.
    attr_accessor :content_security_policy

    # @return [Integer, nil] requests one client may make to each expensive
    #   group (search and palette, graph JSON, impact) per {#rate_limit_period};
    #   nil or 0 turns the limit off. Counted in this process only.
    attr_accessor :rate_limit

    # @return [Numeric] the window, in seconds, that {#rate_limit} counts over.
    attr_accessor :rate_limit_period

    # @return [Proc] maps the request to the client the budget is counted
    #   for; the remote IP by default. A host behind SSO may key by user.
    attr_accessor :rate_limit_key

    # @return [Array<String>] extra origins (`https://map.example.com`) whose
    #   Host the token-less loopback mode accepts and whose Origin the write
    #   routes accept, besides the request's own origin. Loopback host names
    #   are always accepted.
    attr_accessor :allowed_origins

    # @return [String, nil] the address reviewers reach the host application
    #   at, such as `https://staging.example.com` (woods-map#76). Absolute
    #   links the map hands out (focus URLs, `.mmd` and `.md` URLs, the links
    #   in a pull-request comment) start with it instead of the request's own
    #   origin, which behind a proxy can be an internal name. A path prefix a
    #   proxy strips may follow the host. Nil uses the request's origin.
    #   Defaults to `WOODS_MAP_PUBLIC_URL`. See docs/DEPLOYMENT.md.
    attr_reader :public_url

    # @param value [String, nil]
    # @raise [ArgumentError] unless an absolute http(s) URL (see {WoodsMap::PublicUrl.normalize})
    def public_url=(value)
      @public_url = PublicUrl.normalize(value)
    end

    # Default signed cookie lifetime for browser token sessions (14 days).
    DEFAULT_SESSION_TTL = 14 * 24 * 60 * 60

    def initialize
      @index_dir = default_index_dir
      @rate_limiter_mutex = Mutex.new
      @token = ENV.fetch('WOODS_MAP_TOKEN', nil)
      @basic_auth = ENV.fetch('WOODS_MAP_BASIC_AUTH', nil)
      @authorize = nil
      @require_token = false
      @session_ttl = DEFAULT_SESSION_TTL
      @guide_enabled = false
      initialize_guide
      @cookie_name = 'woods_map_session'
      @system_name = nil
      @landscape_actors = []
      @content_security_policy = nil
      @rate_limit = 120
      @rate_limit_period = 60
      @rate_limit_key = ->(request) { request.remote_ip }
      @allowed_origins = parse_env_list('WOODS_MAP_ALLOWED_ORIGINS')
      @allowed_cidrs = parse_env_list('WOODS_MAP_ALLOWED_CIDRS')
      self.public_url = ENV.fetch('WOODS_MAP_PUBLIC_URL', nil)
    end

    # @return [Boolean] whether expensive endpoints are rate limited
    def rate_limited?
      rate_limit.to_i.positive? && rate_limit_period.to_f.positive?
    end

    # The in-process counter behind {#rate_limit}, built on first use so a
    # budget set in a host initializer is the one counted.
    #
    # @return [WoodsMap::RateLimiter]
    def rate_limiter
      @rate_limiter_mutex.synchronize do
        if @rate_limiter.nil? || !@rate_limiter.configured_for?(rate_limit, rate_limit_period)
          @rate_limiter = RateLimiter.new(limit: rate_limit.to_i, period: rate_limit_period.to_f)
        end
        @rate_limiter
      end
    end

    # @return [Boolean] whether a usable token is configured
    def token?
      !token.nil? && !token.to_s.strip.empty?
    end

    # @return [Array(String, String), nil] normalized [username, password] pair
    def basic_auth_credentials
      pair = raw_basic_auth_pair
      return nil unless pair.is_a?(Array) && pair.size == 2

      user, pass = pair.map { |v| v.to_s.strip }
      return nil if user.empty? || pass.empty?

      [user, pass]
    end

    # @return [Boolean] whether HTTP Basic credentials are configured
    def basic_auth?
      !basic_auth_credentials.nil?
    end

    # @return [Pathname] where guide conversations are kept
    def guide_chats_path
      guide_chats_dir ? Pathname.new(guide_chats_dir.to_s) : index_path.join('explorer', 'chats')
    end

    # @return [Pathname]
    def index_path
      Pathname.new(index_dir.to_s)
    end

    # The one-line warning the engine logs after the host has initialized, or
    # nil when the mount has a remote access policy configured.
    #
    # @return [String, nil]
    def boot_warning
      return nil if token?

      if require_token
        'Woods Map refuses every request: config.require_token is set and no token is configured ' \
          '(config.token or WOODS_MAP_TOKEN).'
      elsif basic_auth? || authorize || Array(allowed_cidrs).any?
        nil
      else
        'Woods Map serves loopback requests only: no remote auth is configured (WOODS_MAP_TOKEN, ' \
          'WOODS_MAP_BASIC_AUTH, WOODS_MAP_ALLOWED_CIDRS, or config.authorize).'
      end
    end

    private

    def raw_basic_auth_pair
      case basic_auth
      when String then basic_auth.split(':', 2)
      when Hash then basic_auth.transform_keys(&:to_s).values_at('username', 'password')
      when Array then basic_auth.first(2)
      end
    end

    def parse_env_list(var)
      ENV.fetch(var, '').split(/[,\s]+/).reject(&:empty?)
    end

    def initialize_guide
      @guide_chat_options = {}
      @guide_mcp_command = nil
      @guide_mcp_url = nil
      @guide_mcp_token = nil
      @guide_mcp_servers = 2
      @guide_mcp_idle_seconds = 600
      @guide_mcp_wait_seconds = 10
      @guide_heartbeat_seconds = 15
      @guide_max_concurrent_streams = 2
      @guide_token_budget = 60_000
      @guide_tool_calls = 12
      @guide_turns = 10
      @guide_seconds = 120
      @guide_chats_dir = nil
      @guide_chat_factory = nil
    end

    def default_index_dir
      if defined?(Rails) && Rails.respond_to?(:root) && Rails.root
        Rails.root.join('tmp/woods')
      else
        Pathname.new('tmp/woods')
      end
    end
  end
end
