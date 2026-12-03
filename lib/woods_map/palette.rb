# frozen_string_literal: true

module WoodsMap
  # The search palette's hits (B8-Search): units, routes, tables and files
  # matching a few typed characters, grouped with counts and a completeness
  # line, all from the pinned generation.
  class Palette
    GROUPS = %w[units routes tables files].freeze
    PER_GROUP = 5
    # Overlay types that duplicate a file's primary code unit under the file path.
    OVERLAY_TYPES = %w[caching].freeze
    # Secondary bookkeeping/test/overlay types ranked after runtime application
    # code in unfiltered search and palette results.
    SECONDARY_TYPES = %w[caching test_mapping test_support factory doc migration].freeze

    # @param repository [WoodsMap::Repository]
    # @param query [String]
    def initialize(repository, query)
      @repository = repository
      @query = query.to_s.strip
    end

    # @return [Hash] groups with hits, and the completeness line
    def to_h
      return { 'query' => @query, 'groups' => [], 'complete' => true } if @query.empty?

      { 'query' => @query, 'groups' => [units_group, routes_group, tables_group, files_group].reject do |g|
        g['total'].zero?
      end,
        'complete' => @complete != false, 'generation' => @repository.generation_number }
    end

    private

    def search(types, limit: 40)
      query_arg = @query.include?(' ') ? @query : Regexp.escape(@query)
      result = @repository.search(query_arg, fields: %w[identifier], types: types, limit: limit)
      @complete = false if result['partial'] || result['complete'] == false
      rows = Array(result['results'])
      rows = tokenized_fallback(types) if rows.empty? && @query.include?(' ')
      rows
    rescue ArgumentError
      []
    end

    def tokenized_fallback(types)
      return [] unless @repository.respond_to?(:graph)

      tokens = @query.downcase.split(/\s+/).reject(&:empty?)
      return [] if tokens.empty?

      Hash(@repository.graph['nodes']).filter_map do |identifier, node|
        next unless node.is_a?(Hash)
        next if types&.exclude?(node['type'])

        haystack = "#{identifier} #{node['file_path']}".downcase
        next unless tokens.all? { |t| haystack.include?(t) }

        { 'identifier' => identifier, 'type' => node['type'], 'file_path' => node['file_path'] }
      end
    end

    def units_group
      results = rank_unit_results(search(nil, limit: 150).reject { |r| %w[route database_table].include?(r['type']) })
      group('units', results.map do |r|
        { 'label' => r['identifier'], 'type' => r['type'],
          'detail' => [r['type'].to_s.tr('_', ' '), r['file_path']].compact.join(', ') }
      end)
    end

    def rank_unit_results(results)
      deduped = deduplicate_overlays(results)
      return deduped.each_with_index.sort_by { |r, idx| [secondary_rank(r), idx] }.map(&:first) if @query.include?(' ')

      deduped.sort_by { |r| [secondary_rank(r), NameRank.call(r['identifier'], @query), r['identifier'], r['type']] }
    end

    def deduplicate_overlays(results)
      primary_paths = results.reject { |r| overlay?(r) }.filter_map { |r| r['file_path'] }.to_set
      results.reject { |r| overlay?(r) && primary_paths.include?(r['file_path'] || r['identifier']) }
    end

    def secondary_rank(result) = secondary?(result) ? 1 : 0

    def overlay?(result)
      OVERLAY_TYPES.include?(result['type'])
    end

    def secondary?(result)
      SECONDARY_TYPES.include?(result['type'])
    end

    def routes_group
      results = search(%w[route]).select { |r| r['type'] == 'route' }
      group('routes', results.map { |r| { 'label' => r['identifier'], 'type' => r['type'], 'detail' => r['type'] } })
    end

    def tables_group
      results = search(%w[database_table])
      group('tables', results.map do |r|
        { 'label' => r['identifier'].sub('table:', ''), 'identifier' => r['identifier'],
          'type' => 'database_table', 'detail' => 'table' }
      end)
    end

    def files_group
      tokens = @query.downcase.split(/\s+/).reject(&:empty?)
      files = @repository.file_map.keys.select do |path|
        down = path.downcase
        tokens.all? { |token| down.include?(token) }
      end.sort
      items = files.map do |path|
        count = @repository.file_owners(path).size
        unresolved = @repository.unresolved_file_identifiers(path).size
        detail = "file, #{count} #{'unit'.pluralize(count)}"
        detail += ", #{unresolved} unresolved" if unresolved.positive?
        { 'label' => path, 'file_path' => path, 'type' => 'file', 'detail' => detail }
      end
      group('files', items)
    end

    def group(name, items)
      { 'name' => name, 'total' => items.size, 'items' => items.first(PER_GROUP).map do |i|
        i['type'] == 'file' ? i : i.merge('identifier' => i['identifier'] || i['label'])
      end }
    end
  end
end
