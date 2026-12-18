# frozen_string_literal: true

module WoodsMap
  # Typed-identity population reconciliation and change classification for
  # {RangeReport} so overlapping changed/affected/tests are never double-counted
  # and dependency-only changes stay distinct from code changes.
  module RangePopulation
    module_function

    # @param report [WoodsMap::RangeReport]
    # @return [Hash{Symbol => Object}]
    def build(report)
      overlaps = overlaps_for(identity_sets(report))
      change_counts(report).merge(
        affected_total: report.affected.size,
        tests_total: report.tests.size,
        categories: category_counts(report.affected),
        coverage_gaps: report.coverage.reject { |_, value| value.to_s == 'complete' }.keys,
        unknowns_count: report.unknowns.size,
        **overlaps
      )
    end

    # @param record [Hash, nil] a changed record
    # @return [Boolean] whether only dependency edges moved (not a code change)
    def dependency_only?(record)
      record.is_a?(Hash) && record['status'].to_s == 'modified' &&
        Array(record['facets']).map(&:to_s).uniq == ['dependencies'] && !source_moved?(record)
    end

    # @param record [Hash, nil] a changed record
    # @return [Boolean] whether source code was added, removed, or modified
    def code_change?(record)
      return false unless record.is_a?(Hash)

      %w[added removed].include?(record['status'].to_s) ||
        Array(record['facets']).map(&:to_s).include?('source') || source_moved?(record)
    end

    # @param records [Array<Hash>]
    # @return [Array<Array(String, String)>]
    def typed_identities(records)
      Array(records).grep(Hash).filter_map do |record|
        id = record['identifier'].to_s
        [id, record['type'].to_s] unless id.empty?
      end
    end

    def source_moved?(record)
      sc = record['source_changes']
      sc.is_a?(Hash) && (sc['added_lines'].to_i.positive? || sc['removed_lines'].to_i.positive?)
    end

    def identity_sets(report)
      { changed: typed_identities(report.changed).to_set,
        affected: typed_identities(report.affected).to_set,
        tests: typed_identities(report.tests).to_set }
    end

    def overlaps_for(ids)
      { changed_affected_overlap: (ids[:changed] & ids[:affected]).size,
        affected_tests_overlap: (ids[:affected] & ids[:tests]).size,
        changed_tests_overlap: (ids[:changed] & ids[:tests]).size,
        distinct_total: (ids[:changed] | ids[:affected] | ids[:tests]).size }
    end

    def category_counts(records)
      types = Array(records).grep(Hash).map { |r| r['type'].to_s }
      schema = types.count { |t| ImpactMediation::SCHEMA_TYPES.include?(t) }
      test_units = types.count { |t| ImpactMediation::TEST_TYPES.include?(t) }
      docs = types.count('doc')
      { code: [types.size - schema - test_units - docs, 0].max, schema: schema, test_units: test_units, docs: docs }
    end

    def change_counts(report)
      code_count = report.changed.count { |c| code_change?(c) }
      dep_only = report.changed.count { |c| dependency_only?(c) }
      { changed_total: report.changed.size, code_changes: code_count, dependency_only_changes: dep_only,
        other_non_code_changes: [report.changed.size - code_count - dep_only, 0].max }
    end
  end
end
