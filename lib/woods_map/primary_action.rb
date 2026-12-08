# frozen_string_literal: true

module WoodsMap
  # Picks the primary default action for a controller's Request flow (Passage)
  # and Lifecycle/Trail views: prefers routed actions with standard RESTful
  # entry names (`index`, `show`, `create`, `update`, `destroy`, `new`, `edit`)
  # and published action facts over raw alphabetical order.
  module PrimaryAction
    RESTFUL_ORDER = %w[index show create update destroy new edit].freeze

    module_function

    # @param unit [Hash] controller or mailer unit
    # @param actions [Array<String>] available actions
    # @return [Array<String>] actions ordered with primary routed RESTful actions first
    def sort(unit, actions)
      return actions if actions.size <= 1 || unit['type'].to_s != 'controller'

      metadata = unit['metadata'] || {}
      routes = metadata['routes'].is_a?(Hash) ? metadata['routes'] : {}
      facts = metadata['action_facts'].is_a?(Hash) ? metadata['action_facts'] : {}
      actions.each_with_index.sort_by do |name, idx|
        [routed_rank(routes, name), restful_rank(name), facts_rank(facts, name), idx]
      end.map(&:first)
    end

    # @param unit [Hash] controller or mailer unit
    # @param actions [Array<String>] available actions
    # @return [String, nil] the primary default action
    def pick(unit, actions)
      sort(unit, actions).first
    end

    def routed_rank(routes, name)
      Array(routes[name]).any? ? 0 : 1
    end

    def restful_rank(name)
      RESTFUL_ORDER.index(name) || RESTFUL_ORDER.size
    end

    def facts_rank(facts, name)
      entry = facts[name]
      entry.is_a?(Hash) && entry.any? ? 0 : 1
    end
  end
end
