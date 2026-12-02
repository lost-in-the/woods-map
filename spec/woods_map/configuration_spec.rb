# frozen_string_literal: true

RSpec.describe WoodsMap::Configuration do
  it 'defaults to a loopback-only, tokenless, guide-off mount under Rails.root/tmp/woods' do
    config = described_class.new
    expect(config.token?).to be(false)
    expect(config.require_token).to be(false)
    expect(config.guide_enabled).to be(false)
    expect(config.index_path.to_s).to end_with('tmp/woods')
  end

  it 'defaults basic auth and allowed CIDRs to off and session_ttl to 14 days' do
    config = described_class.new
    expect(config.basic_auth?).to be(false)
    expect(config.allowed_cidrs).to eq([])
    expect(config.session_ttl).to eq(described_class::DEFAULT_SESSION_TTL)
  end

  it 'treats a blank token as absent' do
    config = described_class.new
    config.token = '   '
    expect(config.token?).to be(false)
  end

  describe '#basic_auth_credentials' do
    it 'parses user:password strings, preserving colons in the password' do
      config = described_class.new
      config.basic_auth = 'dev:s3cr:et'
      expect(config.basic_auth_credentials).to eq(%w[dev s3cr:et])
      expect(config.basic_auth?).to be(true)
    end

    it 'accepts symbol-keyed hashes, string-keyed hashes, and two-element arrays' do
      config = described_class.new
      [
        { username: 'dev', password: 'pw' },
        { 'username' => 'dev', 'password' => 'pw' },
        %w[dev pw]
      ].each do |value|
        config.basic_auth = value
        expect(config.basic_auth_credentials).to eq(%w[dev pw])
      end
    end

    it 'rejects blank or incomplete values' do
      config = described_class.new
      [nil, '', 'dev', 'dev:', ':pw', ' : ', { username: 'dev' }].each do |value|
        config.basic_auth = value
        expect(config.basic_auth_credentials).to be_nil
        expect(config.basic_auth?).to be(false)
      end
    end
  end

  describe 'environment variable defaults' do
    around do |example|
      vars = %w[WOODS_MAP_BASIC_AUTH WOODS_MAP_ALLOWED_CIDRS WOODS_MAP_ALLOWED_ORIGINS]
      saved = vars.index_with { |k| ENV.fetch(k, nil) }
      example.run
    ensure
      saved.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
    end

    it 'reads basic auth, allowed CIDRs, and allowed origins from ENV' do
      ENV['WOODS_MAP_BASIC_AUTH'] = 'leah:secret'
      ENV['WOODS_MAP_ALLOWED_CIDRS'] = '100.64.0.0/10, 10.0.0.0/8'
      ENV['WOODS_MAP_ALLOWED_ORIGINS'] = 'http://map.ts.net:4680 http://100.86.194.104:4680'

      config = described_class.new
      expect(config.basic_auth_credentials).to eq(%w[leah secret])
      expect(config.allowed_cidrs).to eq(%w[100.64.0.0/10 10.0.0.0/8])
      expect(config.allowed_origins).to eq(%w[http://map.ts.net:4680 http://100.86.194.104:4680])
    end
  end

  describe '#boot_warning' do
    it 'warns that only loopback is served while no token is configured' do
      config = described_class.new
      config.token = nil
      expect(config.boot_warning).to include('loopback requests only').and include('WOODS_MAP_TOKEN')
    end

    it 'warns that every request is refused when require_token is set without a token' do
      config = described_class.new
      config.token = nil
      config.basic_auth = 'dev:pw'
      config.authorize = ->(_) { true }
      config.allowed_cidrs = ['100.64.0.0/10']
      config.require_token = true
      expect(config.boot_warning).to include('refuses every request')
    end

    it 'is silent once a token, basic auth, authorize hook, or allowed CIDR is configured' do
      [
        ->(c) { c.token = 'secret' },
        ->(c) { c.basic_auth = 'dev:pw' },
        ->(c) { c.authorize = ->(_) { true } },
        ->(c) { c.allowed_cidrs = ['100.64.0.0/10'] }
      ].each do |configure|
        config = described_class.new
        configure.call(config)
        expect(config.boot_warning).to be_nil
      end
    end
  end
end
