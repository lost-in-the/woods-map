# frozen_string_literal: true

module WoodsMap
  # Orders and folds range-report risk records for the Impact Risks tab
  # (woods-map#182): high-signal kinds (hubs, callbacks, schema/migration risks)
  # appear ahead of repetitive cycles, and multiple cycle records for the same
  # unit fold into one row carrying all underlying evidence.
  class ImpactRisks
    # One rendered row of the Risks table (a single risk, or folded cycle rows for one unit).
    Row = Struct.new(:kind, :unit, :endpoint, :generation, :count, :summary, :evidences, keyword_init: true)

    KIND_PRIORITY = %w[hub callback migration schema security].freeze

    # @param risks [Array<Hash>] raw risk records from a range report
    def initialize(risks)
      @risks = Array(risks)
    end

    # @return [Integer] total raw risk records before folding
    def total
      @risks.size
    end

    # @return [Hash{String => Integer}] raw counts per kind in display order
    def counts_by_kind
      grouped = @risks.group_by { |risk| risk['kind'].to_s }
      ordered_kinds(grouped.keys).index_with { |kind| grouped[kind].size }
    end

    # @return [Array<Row>] risks grouped by kind, with cycle rows folded per unit
    def rows
      grouped = @risks.group_by { |risk| risk['kind'].to_s }
      ordered_kinds(grouped.keys).flat_map do |kind|
        kind == 'cycle' ? fold_cycles(grouped[kind]) : single_rows(grouped[kind])
      end
    end

    private

    def ordered_kinds(kinds)
      kinds.sort_by do |kind|
        if kind == 'cycle'
          [2, 0, kind]
        elsif (idx = KIND_PRIORITY.index(kind))
          [0, idx, kind]
        else
          [1, 0, kind]
        end
      end
    end

    def single_rows(list)
      list.map do |risk|
        Row.new(
          kind: risk['kind'].to_s,
          unit: unit_hash(risk),
          endpoint: risk['endpoint'],
          generation: risk['generation'],
          count: 1,
          summary: evidence_summary(risk['evidence']),
          evidences: [risk['evidence']]
        )
      end
    end

    def fold_cycles(list)
      by_unit = list.group_by { |risk| cycle_key(risk) }
      by_unit.values.map { |group| folded_cycle_row(group) }
             .sort_by { |row| [-row.count, row.unit&.dig('identifier').to_s, row.unit&.dig('type').to_s] }
    end

    def cycle_key(risk)
      unit = risk['unit'].is_a?(Hash) ? risk['unit'] : {}
      [unit['identifier'].to_s, unit['type'].to_s, risk['endpoint'].to_s, risk['generation']]
    end

    def folded_cycle_row(group)
      first = group.first
      summaries = group.map { |risk| evidence_summary(risk['evidence']) }.reject(&:empty?).uniq
      summary = if group.size == 1
                  summaries.first.to_s
                else
                  base = summaries.first
                  base ? "#{group.size} cycles (#{base})" : "#{group.size} cycles"
                end
      Row.new(
        kind: 'cycle',
        unit: unit_hash(first),
        endpoint: first['endpoint'],
        generation: first['generation'],
        count: group.size,
        summary: summary,
        evidences: group.pluck('evidence')
      )
    end

    def unit_hash(risk)
      risk['unit'].is_a?(Hash) ? risk['unit'].merge('generation' => risk['generation']) : nil
    end

    def evidence_summary(evidence)
      if evidence.is_a?(Hash)
        [evidence['family'], evidence['artifact']].compact.join(', ')
      else
        evidence.to_s
      end
    end
  end
end
