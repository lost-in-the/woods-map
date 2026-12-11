# frozen_string_literal: true

require 'time'

module WoodsMap
  # The code view's gutter heat (B8-Code) from the commit table: one level
  # per file, from how recently and how often the table says it changed.
  # The table publishes files per commit, not lines, so heat is per file:
  # the class's own lines share one level and each inlined concern its own.
  #
  # Levels: `h3` (hot) three or more commits in the last four weeks; `h2`
  # (active) a commit in the last 90 days; `h1` (settled) otherwise.
  class PathHeat
    HOT_DAYS = 28
    HOT_COMMITS = 3
    ACTIVE_DAYS = 90
    LEVELS = { 'h3' => 'hot', 'h2' => 'active', 'h1' => 'settled' }.freeze

    # @param table [Woods::PublishedIndex::CommitTable]
    # @param now [Time]
    def initialize(table, now: Time.now.utc)
      @table = table
      @now = now
      @dates = table.commits.to_h { |row| [row['sha'], parse(row['date'])] }
    end

    # @param path [String, nil] an application-relative path
    # @return [String] h1, h2 or h3
    def level(path)
      ages = commit_ages(path)
      return 'h3' if ages.count { |age| age <= HOT_DAYS } >= HOT_COMMITS
      return 'h2' if ages.any? { |age| age <= ACTIVE_DAYS }

      'h1'
    end

    # @param path [String, nil] an application-relative path
    # @return [Integer] commits within {HOT_DAYS}
    def recent_count(path)
      commit_ages(path).count { |age| age <= HOT_DAYS }
    end

    # @param path [String, nil] an application-relative path
    # @return [Integer, nil] whole days since the latest commit, or nil when absent
    def latest_age_days(path)
      commit_ages(path).min&.floor
    end

    # Recency-aware cadence separating a recent burst from a cooling trickle
    # inside the same heat bucket.
    #
    # @param path [String, nil] an application-relative path
    # @return [String]
    def cadence(path)
      latest = latest_age_days(path)
      return 'no commits in table' unless latest

      recent = recent_count(path)
      age_word = latest.zero? ? 'today' : "#{latest}d ago"
      return "#{recent} in #{HOT_DAYS}d, latest #{age_word}" if recent.positive?

      active = commit_ages(path).count { |age| age <= ACTIVE_DAYS }
      return "#{active} in #{ACTIVE_DAYS}d, latest #{age_word}" if active.positive?

      "latest #{age_word}"
    end

    # @param path [String, nil] an application-relative path
    # @return [String] the level's word and the file's commit count, for the gutter's tooltip
    def describe(path)
      count = Array(@table.paths[path.to_s]).size
      "#{LEVELS.fetch(level(path))}: #{count} #{count == 1 ? 'commit' : 'commits'} in the commit table, #{path}"
    end

    private

    def commit_ages(path)
      Array(@table.paths[path.to_s]).filter_map { |sha| @dates[sha] }.map { |time| (@now - time) / 86_400 }
    end

    def parse(value)
      Time.iso8601(value.to_s)
    rescue ArgumentError
      nil
    end
  end
end
