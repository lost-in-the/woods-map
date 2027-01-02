# frozen_string_literal: true

module WoodsMap
  # An integer when a path count is certain, otherwise one branch per
  # interpretation of a published edge. Always split on the same record
  # first so repeated uses of that record make the same choice.
  module BlastPathChoices
    Choice = Struct.new(:record, :values, :size)
    private_constant :Choice

    # Bound work for unusually ambiguous payloads. An unresolved expression
    # stays unknown rather than expanding a product of independent choices.
    MAX_BRANCHES = 256
    private_constant :MAX_BRANCHES

    private

    def edge_weight(record, targets, sources, type, other)
      return if type.empty? || other.empty?
      return 1 if targets.one? && sources.one?
      return if targets.size * sources.size > MAX_BRANCHES

      choice(record, targets.product(sources).map { |a, b| a == type && b == other ? 1 : 0 })
    end

    def choice(record, values)
      return values.first if values.all? { |value| value == values.first }

      size = values.sum { |value| value.is_a?(Choice) ? value.size : 1 }
      Choice.new(record, values, size) if size <= MAX_BRANCHES
    end

    def combine(left, right, operation)
      return left.public_send(operation, right) if left.is_a?(Integer) && right.is_a?(Integer)
      return 1 if operation == :| && [left, right].include?(1)
      return 0 if operation == :* && [left, right].include?(0)
      return if left.nil? || right.nil?

      split(left, right, operation)
    end

    def split(left, right, operation)
      first = [left, right].grep(Choice).min_by(&:record)
      values = first.values.each_index.map do |index|
        a = alternative(left, first.record, index)
        b = alternative(right, first.record, index)
        combine(a, b, operation)
      end
      choice(first.record, values)
    end

    def alternative(value, record, index)
      value.is_a?(Choice) && value.record == record ? value.values[index] : value
    end
  end
end
