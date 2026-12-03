# frozen_string_literal: true

module WoodsMap
  # Classifies hub-mediated paths and builds count reconciliation breakdowns
  # for {ImpactReview}.
  module ImpactMediation
    SCHEMA_TYPES = %w[database_table database_view migration].freeze
    TEST_TYPES = %w[test_mapping test_support factory].freeze

    module_function

    # Return the mediating hub identifier along +identifier+'s blast-radius path
    # when +identifier+ is reached transitively through a hub, or nil otherwise.
    #
    # @param radius [WoodsMap::BlastRadius]
    # @param reached_by_id [Hash{String => WoodsMap::BlastRadius::Affected}]
    # @param identifier [String]
    # @return [String, nil]
    def via_hub(radius, reached_by_id, identifier)
      return nil if radius.focus.include?(identifier)

      affected = reached_by_id[identifier]
      return nil unless affected

      intermediates = Array(affected.path).flat_map { |from, _, to| [from, to] }.uniq
      intermediates.find { |node| node != identifier && radius.focus.exclude?(node) && radius.hubs.key?(node) }
    end

    # Map unit-page 1-hop totals to Impact tab categories over one consistent
    # population (counted = direct + transitive), with documentation and mapped
    # specs reported alongside rather than mixed into the sum.
    #
    # @param radius [WoodsMap::BlastRadius]
    # @param tests_count [Integer]
    # @return [Hash{Symbol => Integer}]
    def reconciliation(radius, tests_count)
      counted = radius.counted
      docs = radius.documentation.size
      schema = counted.count { |a| SCHEMA_TYPES.include?(a.type) }
      test_units = counted.count { |a| TEST_TYPES.include?(a.type) }
      code = [counted.size - schema - test_units, 0].max
      { code: code, tests: tests_count, schema: schema, docs: docs,
        direct: radius.direct.size, transitive: radius.transitive.size, total: counted.size }
    end

    def coverage_of(graph, identifier)
      Array(graph.dig('reverse_via', identifier)).select { |e| e['via'] == 'test_coverage' }.pluck('source')
    end
  end
end
