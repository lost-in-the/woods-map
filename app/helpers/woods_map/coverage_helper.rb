# frozen_string_literal: true

module WoodsMap
  # Plain words for the coverage values Woods' range report records (Pillar 5's jargon scrub):
  # a reader sees "not computed in this generation", and the raw value stays in the title.
  module CoverageHelper
    COVERAGE_LABELS = {
      'not_computed' => 'not computed in this generation', 'retained_payloads' => 'full retained snapshots',
      'snapshot_binding_unavailable' => 'snapshot unavailable', 'flow_index_unavailable' => 'flow index unavailable'
    }.freeze

    # @param value [String, nil] a coverage value from the report
    # @return [String] the value in plain words ("not recorded" when absent)
    def self.words(value)
      return 'not recorded' if value.blank?

      COVERAGE_LABELS.fetch(value.to_s) { value.to_s.tr('_', ' ') }
    end

    # @param value [String, nil] a coverage value from the report
    # @return [ActiveSupport::SafeBuffer] the value in plain words, its raw form in the title
    def coverage_label(value)
      return tag.span('not recorded', class: 'mut') if value.blank?

      tag.span(CoverageHelper.words(value), title: value.to_s)
    end
  end
end
