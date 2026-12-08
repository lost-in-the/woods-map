# frozen_string_literal: true

require 'ipaddr'
require 'uri'
require 'woods/mcp/origin_policy'

module WoodsMap
  # Network, Host-header, and Origin checks (M8).
  #
  # Token-less local or private-CIDR access requires a trusted Host header
  # (`localhost`, `127.0.0.1`, `[::1]`, or an entry in `allowed_origins`),
  # which stops a DNS-rebinding page from reading the map through the browser.
  # State-changing requests must also come from the map's own origin (or an
  # allowed origin), judged by Origin, then Referer, then Sec-Fetch-Site.
  module OriginProtection
    extend ActiveSupport::Concern

    included do
      helper_method :loopback_request?
    end

    private

    # @return [Boolean] whether the request arrived from a loopback address
    def loopback_request?
      IPAddr.new(request.remote_ip.to_s).loopback?
    rescue IPAddr::InvalidAddressError
      false
    end

    # @return [Boolean] whether the request arrived from a configured allowed CIDR
    def allowed_cidr_request?
      cidrs = Array(woods_map_config.allowed_cidrs)
      return false if cidrs.empty?

      ip = IPAddr.new(request.remote_ip.to_s)
      cidrs.any? { |cidr| cidr_includes?(cidr, ip) }
    rescue IPAddr::InvalidAddressError
      false
    end

    def cidr_includes?(cidr, ip)
      IPAddr.new(cidr.to_s.strip).include?(ip)
    rescue IPAddr::InvalidAddressError
      false
    end

    # The raw Host header, never X-Forwarded-Host (a page can set that on a
    # same-origin fetch once it has rebound a name to 127.0.0.1).
    #
    # @return [Boolean] whether the request named a loopback or allowed host
    def loopback_host?
      host = request.get_header('HTTP_HOST')
      return false if host.blank?

      origin_policy.host_allowed?(host)
    end

    # @return [Woods::MCP::OriginPolicy] loopback names plus the configured origins
    def origin_policy
      Woods::MCP::OriginPolicy.new(allowed_origins: Array(woods_map_config.allowed_origins))
    end

    # Whether a state-changing request came from the map's own origin. A
    # present Origin decides (`null` never matches); without one the Referer's
    # origin decides; without either, a browser's Sec-Fetch-Site must say
    # same-origin. A request with none of the three is a non-browser client,
    # which the auth check still gates.
    #
    # @return [Boolean]
    def same_origin_write?
      origin = request.get_header('HTTP_ORIGIN')
      return trusted_origin?(origin) unless origin.nil?

      referer = request.get_header('HTTP_REFERER').to_s
      return trusted_origin?(origin_of(referer)) unless referer.empty?

      site = request.get_header('HTTP_SEC_FETCH_SITE')
      site.nil? || %w[same-origin none].include?(site)
    end

    # @param origin [String, nil] a serialized origin
    # @return [Boolean] the request's own origin or a configured one
    def trusted_origin?(origin)
      return false if origin.blank?

      normalized = origin.downcase.chomp('/')
      normalized == request.base_url.downcase ||
        Array(woods_map_config.allowed_origins).any? { |allowed| allowed.to_s.downcase.chomp('/') == normalized }
    end

    # @param url [String]
    # @return [String, nil] the URL's origin, without a default port
    def origin_of(url)
      uri = URI.parse(url)
      return nil unless %w[http https].include?(uri.scheme) && uri.host

      default = uri.scheme == 'https' ? 443 : 80
      "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == default}"
    rescue URI::InvalidURIError
      nil
    end
  end
end
