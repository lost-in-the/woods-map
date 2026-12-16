# frozen_string_literal: true

module WoodsMap
  # The Flows tab's rows (B6-Impact-Flows): a flow's steps for the numbered
  # steps component, units linked only when they belong to the pinned
  # generation, changed steps marked M and affected steps with their distance.
  module ImpactFlowsHelper
    # @param row [WoodsMap::ImpactFlows::Row]
    # @param mode [Symbol] :range or :focus (pre-change hypothetical reach)
    # @return [Array<Hash>] steps for `components/steps`
    def flow_step_items(row, mode: :range)
      number = 0
      Array(row.steps).flat_map do |step|
        next [{ n: '', depth: 1, arrow: :return, text: step.label, mech: 'cycle, not expanded again' }] if step.cycle

        number += 1
        [{ n: number, depth: number == 1 ? 0 : 1, arrow: (number == 1 ? nil : :call),
           text: flow_step_text(step, mode: mode),
           mech: flow_step_mech(step) }] + step.lines.map { |line| flow_line_item(line, number == 1 ? 1 : 2) }
      end
    end

    # @param row [WoodsMap::ImpactFlows::Row]
    # @return [ActiveSupport::SafeBuffer] the entry point, its structured route link above it
    def flow_entry(row)
      current = row.generation == current_repository&.generation_number
      route = row.route ? "#{row.route['verb']} #{row.route['path']}".strip.presence : nil
      route_node = route && (current ? unit_link(route, 'route') : ERB::Util.html_escape(route))
      entry_node = current ? trail_entry_link(row.entry_point) : ERB::Util.html_escape(row.entry_point.to_s)
      safe_join([(route_node ? tag.div(route_node, class: 'b') : nil), tag.div(entry_node, class: 'mut')].compact)
    end

    # @param row [WoodsMap::ImpactFlows::Row]
    # @param mode [Symbol] :range or :focus
    # @return [ActiveSupport::SafeBuffer] the changed or focus units the flow passes through
    def flow_changed(row, mode: :range)
      return tag.span('none recorded', class: 'mut') if row.changed.empty?

      tip = mode == :focus ? 'in focus' : 'changed'
      safe_join(row.changed.map { |identifier, _type| safe_join([chip(:modified, tip), ' ', identifier]) }, ', ')
    end

    # @param row [WoodsMap::ImpactFlows::Row]
    # @return [String] where the steps come from
    def flow_layer(row)
      case row.steps_state
      when :shown then "precomputed, gen #{row.generation}"
      when :truncated then "precomputed, gen #{row.generation}, first #{WoodsMap::ImpactFlows::STEP_LIMIT} steps"
      when :historical then "gen #{row.generation}, steps not on this page"
      else "gen #{row.generation}, document unreadable"
      end
    end

    # A rail line for what flow evidence this page has.
    #
    # @param state [Symbol, nil] {WoodsMap::RepositoryFlows#flows_state}
    # @return [Hash] a rail item
    def flow_limit(state)
      text, own = case state
                  when :available then ['flow membership is bounded', 'expanded steps']
                  when :unreadable then ['flow evidence unreadable', 'refused by Woods']
                  when :unsupported then ['no flow readers', 'needs a newer Woods']
                  else ['no flows published', 'precompute_flows']
                  end
      { key: '·', text: text, own: layer_chip(own) }
    end

    # A rail line for whether a range's base generation survives retention (W-11).
    #
    # @param retention [WoodsMap::Retention]
    # @param generation [Integer, nil] the base generation
    # @return [Hash] a rail item
    def retention_limit(retention, generation)
      kept = retention.pinned?(generation) ? 'kept past retention' : "woods:pin[#{generation}] keeps it"
      own = case retention.state
            when :available then kept
            when :unreadable then 'pins unreadable'
            else 'no pin reader'
            end
      { key: '·', text: "base gen #{generation} #{retention.describe(generation)}", own: layer_chip(own) }
    end

    private

    def flow_step_text(step, mode: :range)
      label = if step.linkable
                link_to(step.label,
                        woods_map.unit_path(type: step.type, identifier: step.identifier))
              else
                step.label
              end
      tip = mode == :focus ? 'in focus' : 'changed in this comparison'
      safe_join([(step.distance&.zero? ? chip(:modified, tip) : nil), label].compact, ' ')
    end

    def flow_step_mech(step)
      return step.type.tr('_', ' ') if step.distance.nil? || step.distance.zero?

      "#{step.type.tr('_', ' ')}, affected #{step.distance == 1 ? 'directly' : "at #{step.distance} hops"}"
    end

    def flow_line_item(line, depth)
      arrow = { response: :return, call: :call }[line.kind]
      text = %i[framework more].include?(line.kind) ? tag.span(line.text, class: 'mut') : line.text
      text = safe_join([text, ': ', flow_candidates(line.candidates)]) if line.candidates
      arrow = nil if line.candidates
      { n: '', depth: depth + line.depth, arrow: arrow, text: text, mech: line.mech }
    end
  end
end
