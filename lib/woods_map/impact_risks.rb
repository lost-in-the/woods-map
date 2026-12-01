# frozen_string_literal: true

module WoodsMap
  # Orders and folds range-report risk records for the Impact Risks tab
  # (woods-map#182): high-signal kinds (hubs, callbacks, schema/migration risks)
  # appear ahead of repetitive cycles, and multiple cycle records for the same
  # unit fold into one row carrying all underlying evidence.
  class ImpactRisks
    # One rendered row of the Risks table (a single risk, or folded cycle rows for one unit).
    Row = Struct.new(:kind, :unit, :endpoint, :generation, :count, :summary, :evidences, :units, keyword_init: true)

    KIND_PRIORITY = %w[callback_side_effect_change callback schema migration security].freeze

    # Severity for the Impact overview queue ("Needs review first"): changes in behaviour and
    # schema first, then structure (cycles, bridges), then kinds not listed, and reach notices
    # (hubs) last. No record carries a severity of its own, so the rank comes from the kind.
    TRIAGE_ORDER = %w[callback_side_effect_change callback schema migration security cycle bridge].freeze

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

    # The overview queue: rows by severity, and every hub row folded into one group row that
    # names the hub with the most dependents and counts the rest (Rule 10: no repeated rows).
    #
    # @return [Array<Row>]
    def triage
      all = rows
      ranked = all.reject { |row| row.kind == 'hub' }
                  .each_with_index.sort_by { |row, index| [triage_rank(row.kind), index] }.map(&:first)
      ranked + hub_group(all.select { |row| row.kind == 'hub' })
    end

    # @param row [Row] a hub row
    # @return [Integer, nil] the hub's published dependent count (per identifier)
    def self.dependent_count(row)
      fact = fact_of(row)
      fact.is_a?(Hash) ? fact['dependent_count'] : nil
    end

    # @param row [Row] a cycle row
    # @return [Array<String>] the cycle's units in order, when the record names them
    def self.cycle_path(row)
      evidence = row.evidences.first
      return [] unless evidence.is_a?(Hash)

      path = evidence['fact'].is_a?(Array) ? evidence['fact'] : evidence['cycle']
      Array(path).map(&:to_s)
    end

    # The callbacks a callback side-effect record shows in the later snapshot and not in the
    # earlier one, each with what it writes or enqueues.
    #
    # @param row [Row] a callback row
    # @return [Array<Hash>] callback hashes as Woods recorded them
    def self.callback_changes(row)
      evidence = row.evidences.first
      return [] unless evidence.is_a?(Hash)

      after = Array(evidence['after']).grep(Hash)
      before = Array(evidence['before']).grep(Hash)
      after - before
    end

    def self.fact_of(row)
      evidence = row.evidences.first
      evidence.is_a?(Hash) ? evidence['fact'] : nil
    end
    private_class_method :fact_of

    private

    def triage_rank(kind)
      TRIAGE_ORDER.index(kind) || TRIAGE_ORDER.size
    end

    def hub_group(hubs)
      return hubs if hubs.size <= 1

      top = hubs.max_by { |row| self.class.dependent_count(row).to_i }
      [Row.new(kind: 'hub', unit: top.unit, endpoint: top.endpoint, generation: top.generation, count: hubs.size,
               summary: top.summary, evidences: [top.evidences.first] + (hubs - [top]).flat_map(&:evidences),
               units: hubs.map(&:unit))]
    end

    def ordered_kinds(kinds)
      kinds.sort_by do |kind|
        if kind == 'hub'
          [3, 0, kind]
        elsif kind == 'cycle'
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
