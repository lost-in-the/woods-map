# frozen_string_literal: true

module WoodsMap
  # Woods' quick source check, kept per index and generation for a short
  # while. The check reads and hashes source files, so running it on
  # every request costs each page that time for an answer that rarely
  # changes within seconds. A source edit shows within {TTL} seconds; a new
  # generation is a new key and is checked at once.
  module FreshnessCache
    # Seconds a freshness answer is reused.
    TTL = 30
    # Keys kept; the oldest is dropped beyond this.
    MAX_ENTRIES = 16

    @mutex = Mutex.new
    @entries = {}
    @inflight = {}

    class << self
      # @param key [Array] index directory, payload directory and generation
      # @yieldreturn [Hash] a fresh Woods freshness report
      # @return [Hash] the cached report, or the block's
      def fetch(key, &block)
        cached = fresh_entry(key)
        return cached if cached

        key_lock = @mutex.synchronize { @inflight[key] ||= Mutex.new }
        key_lock.synchronize { compute_once(key, &block) }
      ensure
        @mutex.synchronize { @inflight.delete(key) if key_lock && !key_lock.locked? }
      end

      # Run or return the cached quick freshness check for a served generation,
      # honoring +WOODS_SOURCE_ROOT+ and Woods' relocated-root re-resolution.
      #
      # @param index_dir [Pathname, String]
      # @param payload_dir [Pathname, String]
      # @param generation [Integer]
      # @return [Hash]
      def check(index_dir:, payload_dir:, generation:)
        explicit = explicit_source_root
        fetch([index_dir.to_s, payload_dir.to_s, generation, explicit]) do
          options = status_options(index_dir: index_dir, payload_dir: payload_dir,
                                   generation: generation, explicit: explicit)
          Woods::SourceInputs::Status.new(**options).call
        end
      end

      # Forget every answer (specs, and a host that wants a check now).
      #
      # @return [void]
      def reset!
        @mutex.synchronize do
          @entries.clear
          @inflight.clear
        end
      end

      private

      def fresh_entry(key)
        now = Time.current
        cached = @mutex.synchronize { @entries[key] }
        cached.last if cached && now - cached.first < TTL
      end

      def compute_once(key)
        cached = fresh_entry(key)
        return cached if cached

        now = Time.current
        report = yield
        @mutex.synchronize do
          @entries.delete(key)
          @entries[key] = [now, report]
          @entries.shift while @entries.size > MAX_ENTRIES
        end
        report
      end

      def explicit_source_root
        value = ENV.fetch('WOODS_SOURCE_ROOT', '').to_s
        value.strip.empty? ? nil : value
      end

      def status_options(index_dir:, payload_dir:, generation:, explicit:)
        options = { output_dir: index_dir, payload_dir: payload_dir,
                    generation: generation, mode: 'quick', root: explicit }
        if supports_relocated_root? && explicit.nil? && defined?(Woods::MCP::ServedIdentity)
          options[:relocated_root] = Woods::MCP::ServedIdentity.app_root(index_dir.to_s)
        end
        options
      end

      def supports_relocated_root?
        Woods::SourceInputs::Status.instance_method(:initialize).parameters.any? do |_kind, name|
          name == :relocated_root
        end
      end
    end
  end
end
