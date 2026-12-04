# frozen_string_literal: true

module WoodsMap
  # Plain words for the coverage values Woods' range report records (Pillar 5's jargon scrub):
  # a reader sees "not checked", and the raw value stays in the title. The words come from
  # CopyHelper, the one vocabulary (docs/design/PRODUCT_LANGUAGE.md).
  module CoverageHelper
    # @param value [String, nil] a coverage value from the report
    # @return [String] the value in plain words ("not recorded" when absent)
    def self.words(value)
      CopyHelper.coverage_words(value)
    end

    # @param value [String, nil] a coverage value from the report
    # @return [ActiveSupport::SafeBuffer] the value in plain words, its raw form in the title
    def coverage_label(value)
      return tag.span('not recorded', class: 'mut') if value.blank?

      tag.span(CoverageHelper.words(value), title: value.to_s)
    end
  end
end
