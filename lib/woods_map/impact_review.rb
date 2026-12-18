# frozen_string_literal: true

module WoodsMap
  # What the impact tabs say about a blast radius on one generation: the risk
  # rules that can run without a range (E-5), the tests to run first and the
  # gaps, the unknowns the index reported and the boundary of every layer
  # (E-10). A rule that cannot run is listed as skipped, never dropped.
  class ImpactReview
    Finding = Struct.new(:severity, :text, :where, :evidence, :layer, :rule, :via_hub, :via_hub_dependents,
                         keyword_init: true)
    Rule = Struct.new(:name, :severity, :needs, :layer, :result, keyword_init: true)
    TestRow = Struct.new(:spec, :spec_type, :covers, :covered_units, :reaches, :layer, :direct, :via_hub,
                         :via_hub_dependents, keyword_init: true)
    Gap = Struct.new(:severity, :text, :why, :layer, :identifier, :type, keyword_init: true)
    EntryPointGap = Struct.new(:identifier, :type, :distance, keyword_init: true)
    Unknown = Struct.new(:kind, :where, :why, :resolves, keyword_init: true)

    # The rule registry of B8-Impact-Risks: name, severity, what it needs, layer, and what blocks it here.
    RULES = [
      ['template reads an unassigned @variable', 'note', 'view instance_variables + action assigns', 'structural',
       'per-action facts'],
      ['job without retry touched', 'note', 'job retry_on / discard_on', 'job metadata', nil],
      ['key unit touched', 'blocking', 'graph_analysis.hubs', 'typed edges', nil],
      ['bridge touched', 'blocking', 'graph_analysis.bridges', 'typed edges', nil],
      ['cycle entered', 'note', 'graph_analysis.cycles', 'typed edges', nil],
      ['cross-database association added', 'blocking', 'association.through_db, both generations',
       'model metadata', 'a range'],
      ['callback side effect changed', 'note', 'callbacks.side_effects, both generations', 'resolved chain',
       'a range'],
      ['filter chain changed', 'note', 'filters.applies_to, both generations', 'resolved chain',
       'a range'],
      ['foreign key dropped', 'blocking', 'foreign_keys, both generations', 'model metadata', 'a range']
    ].freeze

    # What each layer of the index proves (B8-Impact-Unknown).
    LAYERS = [
      ['structural facts', 'the booted development environment that extracted gen %<gen>s',
       'another Rails env, a feature flag, a database-dependent column'],
      ['typed edges', 'a recorded dependency and its mechanism',
       'that changing the target breaks the source; code_reference edges are static reads'],
      ['static flows', 'operations in source order with async hops marked',
       'that the path ran; receiverless and dynamic calls stay unexpanded'],
      ['callback side effects', 'method-body analysis of symbol callbacks', 'proc and lambda callbacks, skipped'],
      ['history', 'commits on this branch, the recent ones per unit',
       'unmerged branches; older history once Woods records it'],
      ['test coverage', 'heuristic spec ↔ unit mapping', 'that the spec exercises the changed lines'],
      ['outside the index', '—',
       'runtime values, query plans, latency, authorization, rendered output, external services']
    ].freeze

    # Unresolved renders around a radius are read from every involved unit;
    # at a hub that is most of the generation, so they are kept per
    # generation and involved set.
    # Unit types a test can be expected to cover.
    TESTABLE = %w[model controller mailer job service poro concern view_template component view_component
                  serializer].freeze

    # @param repository [WoodsMap::Repository]
    # @param radius [WoodsMap::BlastRadius]
    def initialize(repository, radius)
      @repository = repository
      @radius = radius
      @graph = repository.graph
      @analysis = repository.graph_analysis
      @ivar_rule = UnassignedIvarRule.outcome(repository, radius)
    end

    # @return [Array<Finding>] the findings of the rules that ran, blocking first
    def findings
      @findings ||= begin
        all = hub_findings + bridge_findings + annotate_hub(@ivar_rule.findings) + cycle_findings +
              annotate_hub(job_findings)
        all.sort_by { |f| [f.via_hub ? 1 : 0, f.severity == 'blocking' ? 0 : 1] }
      end
    end

    # @return [Array<Finding>] findings directly on the focus or direct edges (not mediated by a hub)
    def direct_findings = findings.select { |f| f.via_hub.nil? }

    # @return [Array<Finding>] findings reached transitively through a hub
    def hub_mediated_findings = findings.select(&:via_hub)

    # @return [Array<Rule>] every rule with its result, or what it needs to run
    def rules
      RULES.map do |name, severity, needs, layer, blocker|
        result = blocker ? "needs #{blocker}" : findings.count { |f| f.rule == name }
        result = @ivar_rule.result if name == UnassignedIvarRule::NAME
        Rule.new(name: name, severity: severity, needs: needs, layer: layer, result: result)
      end
    end

    # @return [Array<TestRow>] the specs mapped to the focus, direct dependents, then deeper units
    def tests = @tests ||= ImpactMediation.test_rows(@radius, @graph, reached_by_id)

    # @return [Array<TestRow>] tests mapped directly to focus units or direct dependents
    def direct_tests = tests.select(&:direct)

    # @return [Array<TestRow>] tests reached transitively (2+ hops or via a hub)
    def transitive_tests = tests.reject(&:direct)

    # @return [Array<String>] testable focus units with zero mapped tests
    def untested_focus
      @radius.focus.select { |id| untestable_or_covered?(id) == false }
    end

    # @return [Array<EntryPointGap>] entry points in the focus or reach with no mapped test
    def unmapped_entry_points = @unmapped_entry_points ||= ImpactMediation.unmapped_entry_points(@radius, @graph)

    # @return [Hash{Symbol => Integer}] breakdown mapping reached units to Impact tab totals
    def reconciliation = ImpactMediation.reconciliation(@radius, tests.size)

    # @return [Hash{Symbol => Integer}] typed-identity reconciliation with affected/test overlap and coverage gaps
    def population = @population ||= ImpactMediation.population(@radius, tests, gaps_count: gaps.size)

    # @return [Array<Gap>] units in the focus or one edge away with no mapped test
    def gaps
      pairs = (@radius.focus.map { |id| [id, @radius.type_of(id)] } +
               @radius.direct.map { |a| [a.identifier, a.type] }).uniq
      pairs.select { |id, type| TESTABLE.include?(type) && coverage_of(id, type).empty? }.map do |id, type|
        blocking = findings.any? { |f| f.where == id && f.severity == 'blocking' }
        Gap.new(severity: blocking ? 'blocking' : 'note', text: "#{id} has no mapped test", layer: 'test_mapping',
                identifier: id, type: type,
                why: blocking ? 'a blocking finding names it; no spec reaches it' : 'no test_coverage edge reaches it')
      end
    end

    # @return [Array<Unknown>] what the index reported it could not resolve around the radius
    def unknowns
      @unknowns ||= ImpactUnknowns.new(@repository, @radius, @analysis).then do |radius|
        radius.unresolved_renders + @ivar_rule.unknowns + radius.unresolvable_routes + radius.volatile_dependencies
      end
    end

    # @return [Array<Array(String, String, String)>] layer, true within, not proven
    def layers = LAYERS.map { |l, within, np| [l, format(within, gen: @repository.generation_number), np] }

    private

    def reached_by_id
      @reached_by_id ||= @radius.reached.each_with_object({}) do |a, map|
        map[[a.identifier, a.type]] = a
        map[a.identifier] ||= a
      end
    end

    def annotate_hub(list)
      list.map do |finding|
        hub = ImpactMediation.via_hub(@radius, reached_by_id, finding.where)
        hub ? Finding.new(**finding.to_h, via_hub: hub, via_hub_dependents: @radius.hubs[hub]) : finding
      end
    end

    def untestable_or_covered?(id)
      type = @radius.type_of(id)
      TESTABLE.exclude?(type) || coverage_of(id, type).any?
    end

    def coverage_of(id, target_type = nil) = ImpactMediation.coverage_of(@graph, id, target_type: target_type)

    def hub_findings
      @radius.focus.select { |id| @radius.hubs.key?(id) }.map do |id|
        Finding.new(severity: 'blocking', text: 'A key unit is in the focus', where: id,
                    evidence: "#{@radius.hubs[id]} units depend on it", layer: 'typed edges', rule: 'key unit touched')
      end
    end

    def bridge_findings
      @radius.focus.select { |id| @radius.bridges.include?(id) }.map do |id|
        Finding.new(severity: 'blocking', text: 'A bridge is in the focus', where: id,
                    evidence: 'the only edge between two parts of the graph', layer: 'typed edges',
                    rule: 'bridge touched')
      end
    end

    def cycle_findings
      @radius.focus.select { |id| @radius.cycles.include?(id) }.map do |id|
        cycle = Array(@analysis['cycles']).find { |c| c.include?(id) }
        Finding.new(severity: 'note', text: 'The focus is on a cycle', where: id,
                    evidence: Array(cycle).join(' → '), layer: 'typed edges', rule: 'cycle entered')
      end
    end

    def job_findings
      ids = @radius.involved.uniq.select { |id| @radius.type_of(id) == 'job' }
      ids.filter_map do |id|
        job = @repository.unit(id, type: 'job')
        next unless job && %w[retry_on discard_on].all? { |key| Array(job.dig('metadata', key)).empty? }

        Finding.new(severity: 'note', text: 'A job with no retry or discard policy is in the radius', where: id,
                    evidence: 'declares no retry_on / discard_on', layer: 'job metadata',
                    rule: 'job without retry touched')
      end
    end
  end
end
