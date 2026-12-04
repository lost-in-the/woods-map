# frozen_string_literal: true

require 'rack/utils'
require 'digest'

module WoodsMap
  # The access gate (D-4): bearer token / signed cookie, HTTP Basic auth,
  # host `config.authorize`, or a trusted local/CIDR request when no credentials
  # are configured. The session cookie holds a SHA-256 digest of the token,
  # never the token itself.
  module Authentication
    extend ActiveSupport::Concern
    include OriginProtection

    # Shown when a presented token does not match the configured one.
    REJECTED = 'That token was not accepted.'

    private

    def authenticated?
      authenticated_by_token? || authenticated_by_cookie? || authenticated_by_basic_auth? ||
        authorized_by_host? || trusted_network_without_credentials?
    end

    def authenticated_by_token?
      presented = request.authorization.to_s.sub(/\ABearer\s+/i, '')
      !presented.empty? && token_matches?(presented)
    end

    def authenticated_by_cookie?
      return false unless woods_map_config.token?

      stored = cookies.signed[woods_map_config.cookie_name].to_s
      !stored.empty? && Rack::Utils.secure_compare(token_digest, stored)
    end

    def authenticated_by_basic_auth?
      return false if woods_map_config.require_token

      expected = woods_map_config.basic_auth_credentials
      return false unless expected && request.authorization.to_s.match?(/\ABasic\s+/i)

      user, pass = ActionController::HttpAuthentication::Basic.user_name_and_password(request)
      secure_equal?(user, expected[0]) && secure_equal?(pass, expected[1])
    end

    def authorized_by_host?
      woods_map_config.authorize.present? && !credentials_required?
    end

    def trusted_network_without_credentials?
      return false if credentials_required?

      (loopback_request? || allowed_cidr_request?) && loopback_host?
    end

    def credentials_required?
      woods_map_config.token? || woods_map_config.basic_auth? || woods_map_config.require_token
    end

    def secure_equal?(actual, expected)
      Rack::Utils.secure_compare(Digest::SHA256.hexdigest(actual.to_s), Digest::SHA256.hexdigest(expected.to_s))
    end

    # @param presented [String]
    # @return [Boolean]
    def token_matches?(presented)
      woods_map_config.token? && secure_equal?(woods_map_config.token, presented)
    end

    def store_session_cookie
      cookie = { value: token_digest, httponly: true, same_site: :lax, secure: request.ssl? }
      cookie[:expires] = Time.current + woods_map_config.session_ttl if woods_map_config.session_ttl
      cookies.signed[woods_map_config.cookie_name] = cookie
    end

    def safe_return_to(path)
      value = path.to_s
      return nil unless value.start_with?('/') && !value.start_with?('//', '/\\') && !value.match?(/[\r\n]/)
      return nil if value.split('?', 2).first == woods_map.new_session_path

      value
    end

    def challenge_http_auth(scheme, message)
      response.headers['WWW-Authenticate'] = %(#{scheme} realm="Woods Map")
      mermaid_request? ? render_text(:unauthorized, message) : head(:unauthorized)
    end

    # @return [String] SHA-256 of the configured token; what the cookie holds
    def token_digest
      Digest::SHA256.hexdigest(woods_map_config.token.to_s)
    end

    # @return [String, nil] a `?token=` worth exchanging on this request
    def query_token
      return nil unless request.get? && woods_map_config.token?

      presented = params[:token].to_s
      presented.empty? ? nil : presented
    end

    # @return [String] the current URL with the `token` parameter removed
    def url_without_token
      path = raw_request_path
      # The mount root may come as /woods/; a slash that ends an identifier stays.
      path = path.chomp('/') if path.length > 1 && params[:identifier].blank?
      query = request.query_parameters.except('token')
      query.empty? ? path : "#{path}?#{query.to_query}"
    end
  end
end
