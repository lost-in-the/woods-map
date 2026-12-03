# frozen_string_literal: true

module WoodsMap
  # One search over the pinned generation in one of three modes (B8-Search):
  # name (identifiers, routes, tables), code (full text over source_code,
  # with the matching lines as snippets) and path (the file map). Supports
  # multi-word tokenized queries, upfront type counts, optional namespace
  # grouping, and pagination past 50 via {ListPage}.
  class SearchResults
    Hit = Struct.new(:identifier, :type, :file_path, :hits, :match, :snippet, :lines, :owners, :namespace,
                     keyword_init: true)

    MODES = %w[name code path].freeze
    GROUPS = %w[flat namespace].freeze
    LIMIT = 50
    MAX_SCAN = 20_000
    STOP_REASONS = {
      'result_limit' => 'showing the first %<limit>d matches; there are more',
      'scan_budget' => 'stopped at the scan budget',
      'regex_timeout' => 'the pattern took too long and was stopped',
      'unreadable_or_corrupt_source' => 'some units could not be read; run woods:validate'
    }.freeze

    # @param repository [WoodsMap::Repository]
    # @param query [String]
    # @param mode [String] one of {MODES}
    # @param types [Array<String>, nil]
    # @param page [String, Integer, nil] 1-based page number
    # @param group [String, nil] 'flat' or 'namespace'
    def initialize(repository, query, mode: 'name', types: nil, page: nil, group: nil) # rubocop:disable Metrics/ParameterLists
      @repository = repository
      @query = query.to_s.strip
      @mode = MODES.include?(mode.to_s) ? mode.to_s : 'name'
      @types = types.presence
      @page_param = page&.to_s
      @group = GROUPS.include?(group.to_s) ? group.to_s : 'flat'
    end

    attr_reader :query, :mode, :group, :types

    def blank? = @query.empty?

    def list_page = @list_page ||= ListPage.new(all_hits, @page_param, per: LIMIT)

    def hits = list_page.items

    def total_hits = list_page.total

    def grouped_hits
      hits.group_by { |hit| hit.namespace.presence || 'Ungrouped' }
          .sort_by { |name, _| [name == 'Ungrouped' ? 1 : 0, name] }
    end

    def complete?
      all_hits
      status = raw.dig('completeness', 'status')
      return status == 'complete' if status

      raw['complete'] != false && !raw['partial']
    end

    def stop_reason
      return nil if complete?

      reason = raw.dig('completeness', 'reason').to_s
      text = format(STOP_REASONS.fetch(reason, 'the search did not finish'), limit: LIMIT)
      scan = raw['scan']
      if reason == 'scan_budget' && scan.is_a?(Hash) && scan['candidate_units']
        text = "stopped after reading #{scan['scanned_units']} of #{scan['candidate_units']} units' source " \
               '(scan budget)'
      end
      text
    end

    def notes = Array(raw['note']).flatten.compact + Array(raw['notes']).flatten.compact

    def type_counts
      @type_counts ||= begin
        all_hits
        source = @unfiltered_name_rows || all_hits
        source.map { |item| item.is_a?(Hash) ? item['type'] : item.type }.compact.tally.sort.to_h
      end
    end

    def nearest
      return [] if blank?

      prefix = @query[0, [@query.size - 1, 2].max]
      found = Array(@repository.search(nil, exact_prefix: prefix, limit: 5)['results']).pluck('identifier').uniq
      found.any? ? found.first(3) : SearchNameQuery.nearest_from_tokens(@repository, @query)
    rescue ArgumentError
      []
    end

    private

    def all_hits = @all_hits ||= blank? ? [] : send("#{@mode}_hits")

    def raw
      @raw ||= case @mode
               when 'code' then @repository.search(Regexp.escape(@query), fields: %w[source_code], types: @types,
                                                                          limit: LIMIT, **scan_budget)
               when 'name' then run_name_search
               else { 'results' => [], 'complete' => true }
               end
    rescue ArgumentError
      @raw = { 'results' => [], 'complete' => true }
    end

    def run_name_search
      response, @unfiltered_name_rows = SearchNameQuery.new(@repository, @query, types: @types).call
      response
    end

    def scan_budget
      return {} unless @repository.respond_to?(:search_scan_budget?) && @repository.search_scan_budget?

      { max_scan: [@repository.status['total_units'].to_i, 1].max.clamp(1, MAX_SCAN) }
    end

    def name_hits
      Array(raw['results']).map do |r|
        Hit.new(identifier: r['identifier'], type: r['type'], file_path: r['file_path'], hits: 1,
                match: r['identifier'], namespace: namespace_for(r['identifier']))
      end
    end

    def namespace_for(identifier)
      parts = identifier.to_s.split('::')
      parts.size > 1 ? parts.first : nil
    end

    def code_hits
      pattern = Regexp.new(Regexp.escape(@query), Regexp::IGNORECASE)
      rows = deduplicate_secondary_code_rows(Array(raw['results']))
      rows.filter_map do |r|
        unit = @repository.unit(r['identifier'], type: r['type'])
        matches = unit ? CompositeSource.new(unit).file_lines.select { |line| line.text.match?(pattern) } : []
        code_hit(r, unit, matches) if matches.any?
      end
    end

    def deduplicate_secondary_code_rows(rows)
      return rows if @types

      primary_paths = rows.reject { |r| Palette::OVERLAY_TYPES.include?(r['type']) }
                          .filter_map { |r| r['file_path'] }.to_set
      rows.reject do |r|
        Palette::OVERLAY_TYPES.include?(r['type']) && primary_paths.include?(r['file_path'] || r['identifier'])
      end
    end

    def code_hit(result, unit, matches)
      shown = matches.first(6)
      Hit.new(identifier: result['identifier'], type: result['type'], file_path: unit['file_path'], hits: matches.size,
              match: matches.first.text.strip, snippet: shown.map(&:text).join("\n"),
              lines: shown.map { |line| line.label.to_i }, namespace: namespace_for(result['identifier']))
    end

    def path_hits
      tokens = SearchNameQuery.tokens(@query)
      paths = @repository.file_map.keys.select do |path|
        down = path.downcase
        tokens.all? { |token| down.include?(token) }
      end.sort
      @raw = { 'complete' => true }
      paths.map do |path|
        owners = @repository.file_owners(path).map { |node| [node['identifier'], node['type']] }
        Hit.new(type: 'file', file_path: path, hits: owners.size, match: path, owners: owners)
      end
    end
  end
end
