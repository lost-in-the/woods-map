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
    # @param reached_by_id [Hash] reached lookup by [identifier, type] or identifier
    # @param identifier [String]
    # @param type [String, nil]
    # @return [String, nil]
    def via_hub(radius, reached_by_id, identifier, type: nil)
      return nil if radius.focus.include?(identifier)

      affected = (type && reached_by_id[[identifier, type]]) || reached_by_id[identifier]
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

    # Entry-point unit types whose missing test mapping is surfaced visibly on the Tests tab.
    ENTRY_POINT_TYPES = %w[controller job mailer scheduled_job].freeze

    # Reconcile typed identities across counted affected units and mapped tests
    # so overlapping test units are never double-counted as distinct units.
    #
    # @param radius [WoodsMap::BlastRadius]
    # @param tests [Array<WoodsMap::ImpactReview::TestRow>]
    # @param gaps_count [Integer] testable focus + direct units with no mapped test
    # @return [Hash{Symbol => Integer}]
    def population(radius, tests, gaps_count: 0)
      counted = Array(radius.counted)
      overlap = test_overlap(radius, counted, tests)
      counted_buckets(counted).merge(
        counted_total: counted.size,
        direct: counted.count { |a| a.distance == 1 },
        transitive: counted.count { |a| a.distance > 1 },
        excluded_docs: radius.show == 'with_docs' ? 0 : Array(radius.documentation).size,
        coverage_gaps: gaps_count,
        **overlap
      )
    end

    # @param radius [WoodsMap::BlastRadius]
    # @param graph [Hash]
    # @return [Array<WoodsMap::ImpactReview::EntryPointGap>]
    def unmapped_entry_points(radius, graph)
      candidates = radius.focus.map { |id| [id, radius.type_of(id), 0] } +
                   radius.counted.map { |a| [a.identifier, a.type, a.distance] }
      candidates.uniq { |id, type, _| [id, type] }
                .select { |id, t, _| ENTRY_POINT_TYPES.include?(t) && coverage_of(graph, id, target_type: t).empty? }
                .map { |id, type, dist| ImpactReview::EntryPointGap.new(identifier: id, type: type, distance: dist) }
    end

    def test_overlap(radius, counted, tests)
      counted_ids = counted.to_set { |a| [a.identifier.to_s, a.type.to_s] }
      test_ids = Array(tests).map { |t| test_identity(radius, t) }.uniq
      overlapping = test_ids.count { |id| counted_ids.include?(id) }
      additional = test_ids.size - overlapping
      { mapped_tests: test_ids.size, overlapping_tests: overlapping,
        additional_tests: additional, distinct_total: counted.size + additional }
    end

    def test_identity(radius, test_row)
      spec = test_row.respond_to?(:spec) ? test_row.spec.to_s : test_row.to_s
      spec_type = test_row.respond_to?(:spec_type) ? test_row.spec_type.to_s.presence : nil
      [spec, spec_type || radius.type_of(spec).presence || 'test_mapping']
    end

    def counted_buckets(counted)
      schema = counted.count { |a| SCHEMA_TYPES.include?(a.type) }
      test_units = counted.count { |a| TEST_TYPES.include?(a.type) }
      counted_docs = counted.count { |a| a.type == 'doc' }
      { code: [counted.size - schema - test_units - counted_docs, 0].max,
        schema: schema, test_units: test_units, counted_docs: counted_docs }
    end

    # @param graph [Hash]
    # @param identifier [String]
    # @param target_type [String, nil]
    # @return [Array<Array(String, String)>] [spec_identifier, spec_type]
    def typed_coverage_of(graph, identifier, target_type: nil)
      primary = graph.dig('nodes', identifier, 'type').to_s
      Array(graph.dig('reverse_via', identifier)).filter_map do |edge|
        next unless edge['via'] == 'test_coverage'
        next if target_type && (edge['type'].to_s.presence || primary) != target_type.to_s

        src = edge['source'].to_s
        [src, edge['source_type'].to_s.presence || graph.dig('nodes', src, 'type').to_s.presence || 'test_mapping']
      end.uniq
    end

    def coverage_of(graph, id, target_type: nil) = typed_coverage_of(graph, id, target_type: target_type).map(&:first)

    # Build typed test rows for focus, direct and transitive units.
    #
    # @param radius [WoodsMap::BlastRadius]
    # @param graph [Hash]
    # @param by_id [Hash]
    # @return [Array<WoodsMap::ImpactReview::TestRow>]
    def test_rows(radius, graph, by_id)
      rows = {}
      test_reaches(radius).each do |pairs, reach, direct|
        pairs.each { |pair| record_spec_rows(rows, pair, reach, direct, radius: radius, graph: graph, by_id: by_id) }
      end
      rows.values
    end

    def record_spec_rows(rows, pair, reach, direct, radius:, graph:, by_id:) # rubocop:disable Metrics/ParameterLists
      id, target_type = pair
      hub = direct ? nil : via_hub(radius, by_id, id, type: target_type)
      typed_coverage_of(graph, id, target_type: target_type).each do |spec, spec_type|
        row = rows[[spec, spec_type]] ||= ImpactReview::TestRow.new(
          spec: spec, spec_type: spec_type, covers: [], covered_units: [], reaches: reach,
          layer: 'test_coverage', direct: direct, via_hub: hub, via_hub_dependents: hub && radius.hubs[hub]
        )
        row.covers << id unless row.covers.include?(id)
        row.covered_units << pair unless row.covered_units.include?(pair)
      end
    end

    def test_reaches(radius)
      [[radius.focus.map { |id| [id, radius.type_of(id)] }, 'the focus', true],
       [radius.direct.map { |a| [a.identifier, a.type] }, 'a direct dependent', true]] +
        radius.transitive.group_by(&:distance).sort.map do |d, list|
          [list.map { |a| [a.identifier, a.type] }, "#{d} hops away", false]
        end
    end
  end
end
