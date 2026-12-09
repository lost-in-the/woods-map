# frozen_string_literal: true

module WoodsMap
  # Display helpers for optional direct relationship evidence in range reports.
  module ImpactRelationshipsHelper
    # The spike only opens evidence for an explicitly selected typed unit.
    # @return [Hash, nil] the report record, without another snapshot read
    def focused_dependency_change(report)
      return unless report.focus.one? && report.focus_type

      change = report.change_of(report.focus.first, report.focus_type)
      change if dependency_change?(change)
    end

    # @return [Boolean] whether an existing unit's published dependencies moved
    def dependency_change?(change)
      change && change['status'] == 'modified' && Array(change['facets']).include?('dependencies')
    end

    # Older or incomplete reports carry no comparable records.
    # @return [Hash, nil] the optional, validated comparison
    def relationship_delta(change)
      delta = change['relationship_changes']
      return unless delta.is_a?(Hash) && %w[complete truncated].include?(delta['coverage'])
      return unless %w[added removed].all? { |side| valid_relationship_side?(delta, side) }

      delta
    end

    def valid_relationship_side?(delta, side)
      rows = delta[side]
      count = delta["#{side}_count"]
      rows.is_a?(Array) && count.is_a?(Integer) && count >= rows.size &&
        rows.all? { |row| row.is_a?(Hash) && row['target'].is_a?(String) }
    end
    private :valid_relationship_side?
  end
end
