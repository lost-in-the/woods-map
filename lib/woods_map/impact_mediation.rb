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
    # population (counted = direct + transitive), with extra documentation (when
    # excluded from counted) and mapped tests reported alongside rather than
    # mixed into the sum.
    #
    # @param radius [WoodsMap::BlastRadius]
    # @param tests_count [Integer]
    # @return [Hash{Symbol => Integer}]
    def reconciliation(radius, tests_count)
      counted = Array(radius.counted)
      buckets = counted_buckets(counted)
      extra_docs = radius.show == 'with_docs' ? 0 : Array(radius.documentation).size
      buckets.merge(docs: extra_docs, tests: tests_count,
                    direct: counted.count { |a| a.distance == 1 },
                    transitive: counted.count { |a| a.distance > 1 }, total: counted.size)
    end

    def counted_buckets(counted)
      schema = counted.count { |a| SCHEMA_TYPES.include?(a.type) }
      test_units = counted.count { |a| TEST_TYPES.include?(a.type) }
      counted_docs = counted.count { |a| a.type == 'doc' }
      code = [counted.size - schema - test_units - counted_docs, 0].max
      { code: code, schema: schema, test_units: test_units, counted_docs: counted_docs }
    end

    def coverage_of(graph, identifier)
      Array(graph.dig('reverse_via', identifier)).select { |e| e['via'] == 'test_coverage' }.pluck('source')
    end
  end
end
