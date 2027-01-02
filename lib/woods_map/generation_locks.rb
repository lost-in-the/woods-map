# frozen_string_literal: true

module WoodsMap
  # Serialize work for the same key without blocking unrelated keys.
  # Waiters retain their place in the registry even if the block raises.
  class GenerationLocks
    Entry = Struct.new(:lock, :users)
    private_constant :Entry

    def initialize
      @mutex = Mutex.new
      @entries = {}
    end

    # @param key [Array, String] generation and lookup options, or a session id
    # @yield the work for this key
    # @return [Object] the result of the block
    def synchronize(key, &block)
      entry = @mutex.synchronize do
        item = @entries[key] ||= Entry.new(Mutex.new, 0)
        item.users += 1
        item
      end
      entry.lock.synchronize(&block)
    ensure
      @mutex.synchronize { @entries.delete(key) if entry && (entry.users -= 1).zero? }
    end
  end
end
