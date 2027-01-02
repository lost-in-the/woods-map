# frozen_string_literal: true

module WoodsMap
  # Name-search execution and tokenized multi-word matching for {SearchResults},
  # computing upfront type counts across all unfiltered matches and ranking by
  # exact/short/prefix match plus graph centrality.
  class SearchNameQuery
    FETCH_LIMIT = 5_000

    # @param repository [WoodsMap::Repository]
    # @param query [String]
    # @param types [Array<String>, nil]
    def initialize(repository, query, types: nil)
      @repository = repository
      @query = query
      @types = types.presence
    end

    # @return [Array(Hash, Array<Hash>)] [raw_response, unfiltered_rows]
    def call
      tokens = self.class.tokens(@query)
      broad = identifier_search(Regexp.escape(@query), types: nil)

      main, rows, preserve_order = fetch_rows(tokens, types: nil, main: broad)
      if @types
        main, filtered, preserve_order = fetch_rows(tokens, types: @types, main: typed_response(broad))
        filtered = filtered.select { |r| @types.include?(r['type']) }
      else
        filtered = rows
      end
      ranked = preserve_order ? order_preserving_rank(filtered) : rank(filtered)
      [result_page(main, ranked), rows]
    end

    # @param text [String]
    # @return [Array<String>]
    def self.tokens(text)
      text.to_s.downcase.split(/\s+/).reject(&:empty?)
    end

    # Close-match identifier suggestions when prefix lookup finds nothing.
    #
    # @param repository [WoodsMap::Repository]
    # @param query [String]
    # @return [Array<String>]
    def self.nearest_from_tokens(repository, query)
      return [] unless repository.respond_to?(:graph)

      parts = tokens(query)
      return [] if parts.empty?

      candidates = Hash(repository.graph['nodes']).keys.filter_map do |id|
        down = id.downcase
        score = parts.count { |t| down.include?(t) || (t.size >= 3 && down.include?(t[0, 3])) }
        [score, id.size, id] if score.positive?
      end
      candidates.sort_by { |score, len, id| [-score, len, id] }.map(&:last).first(3)
    end

    private

    # Woods has already scanned the typed identifier index. Older readers
    # and partial pages still need the prefix, suffix and type-specific calls.
    def exhaustive?(response)
      response['results'].is_a?(Array) && response.dig('completeness', 'status') == 'complete' &&
        response['total_matches'] == response['results'].size &&
        response['complete'] != false
    end

    def typed_response(broad)
      return identifier_search(Regexp.escape(@query), types: @types) unless exhaustive?(broad)

      selected = broad['results'].select { |row| @types.include?(row['type']) }
      broad.merge('results' => selected, 'total_matches' => selected.size)
    end

    def result_page(main, ranked)
      return main.merge('results' => ranked, **completeness(main, ranked.size)) unless exhaustive?(main)

      # The reader limit applies to index lookups. SearchResults paginates all
      # locally ranked rows, including token matches from the full graph.
      details = main.fetch('completeness').merge('total_matches' => ranked.size, 'matched_lower_bound' => ranked.size,
                                                 'has_more' => false)
      main.merge('results' => ranked, 'total_matches' => ranked.size, 'complete' => true, 'completeness' => details)
    end

    def fetch_rows(tokens, types:, main:)
      main, rows, preserve_order =
        tokens.size > 1 ? multiword_rows(main, tokens, types: types) : singleword_rows(main, types: types)
      [main, rows.uniq { |r| [r['identifier'], r['type']] }, preserve_order]
    end

    def singleword_rows(main, types:)
      return [main, main['results'], false] if exhaustive?(main)

      rows = ([main] + side_searches(types: types)).flat_map { |result| Array(result['results']) }
      [main, rows, false]
    end

    def multiword_rows(main, tokens, types:)
      rows = Array(main['results'])
      return [main, rows, true] if rows.any?

      [main, tokenized_graph_rows(tokens, types: types), false]
    end

    def order_preserving_rank(rows)
      rows.each_with_index.sort_by { |row, idx| [secondary_penalty(row), idx] }.map(&:first)
    end

    def tokenized_graph_rows(tokens, types: nil)
      return [] unless @repository.respond_to?(:graph)

      Hash(@repository.graph['nodes']).filter_map do |identifier, node|
        next unless node.is_a?(Hash)
        next if types&.exclude?(node['type'])

        haystack = "#{identifier} #{node['file_path']}".downcase
        next unless tokens.all? { |token| haystack.include?(token) }

        { 'identifier' => identifier, 'type' => node['type'], 'file_path' => node['file_path'] }
      end
    end

    def rank(rows)
      in_degrees = graph_in_degrees
      rows.sort_by do |r|
        [secondary_penalty(r), NameRank.call(r['identifier'], @query), -in_degrees.fetch(r['identifier'], 0),
         r['identifier'], r['type']]
      end
    end

    def graph_in_degrees
      return {} unless @repository.respond_to?(:graph)

      Hash(@repository.graph['reverse_via']).transform_values { |list| Array(list).size }
    end

    def secondary_penalty(row) = @types.nil? && Palette::SECONDARY_TYPES.include?(row['type']) ? 1 : 0

    def side_searches(types:)
      extra_types = types ? (types & %w[database_table route]) : %w[database_table route]
      searches = [identifier_search(nil, exact_prefix: @query, types: types),
                  identifier_search(nil, exact_suffix: "::#{@query}", types: types)]
      searches << identifier_search(Regexp.escape(@query), types: extra_types) if extra_types.any?
      searches
    end

    def completeness(main, found)
      status = main.dig('completeness', 'status')
      main_complete = status ? status == 'complete' : main['complete'] != false
      complete = main_complete && found <= FETCH_LIMIT
      reason = main_complete ? 'result_limit' : main.dig('completeness', 'reason')
      { 'complete' => complete,
        'completeness' => { 'status' => complete ? 'complete' : 'partial',
                            'reason' => complete ? 'exhausted' : reason } }
    end

    def identifier_search(query, types:, **filters)
      @repository.search(query, fields: %w[identifier], types: types, limit: FETCH_LIMIT, **filters)
    rescue ArgumentError
      { 'results' => [] }
    end
  end
end
