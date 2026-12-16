# frozen_string_literal: true

module WoodsMap
  # Builds a unit's {Lifecycle} for the Lifecycle tab, the Passage ladder and
  # the Code outline: the concerns it inlines and, under `?since=` (E-8),
  # what moved in its source (`Since#changed_members`).
  module UnitLifecycle
    extend ActiveSupport::Concern

    private

    def lifecycle_for(unit, dynamic: nil)
      WoodsMap::Lifecycle.new(unit, concern_methods: concern_methods(unit), dynamic: dynamic,
                                    changed: current_since&.changed_members(unit), repository: @repository)
    end

    # concern name => the instance methods it defines, for each concern the unit inlines
    def concern_methods(unit)
      Array(unit.dig('metadata', 'inlined_concerns')).to_h do |name|
        concern = @repository.unit(name, type: 'concern')
        [name, Array(concern&.dig('metadata', 'instance_methods')).map(&:to_s)]
      end
    end

    def load_state_machine_view
      return unless @page.type == 'state_machine'

      @state_machine = WoodsMap::StateMachineView.new(@unit)
      candidate = @unit.dig('metadata', 'model') ||
                  Array(@unit['dependencies']).find { |d| d['type'] == 'model' }&.dig('identifier') ||
                  @unit['identifier'].to_s.split('::', 2).first
      @state_machine_owner = @repository.unit(candidate, type: 'model') if candidate.present?
    end

    def load_code_tab
      @lifecycle = lifecycle_for(@unit)
      @callers = WoodsMap::Callers.for(@repository).by_method(@unit['identifier'], @unit['type'])
      @code = code_view(@unit, lens, @lifecycle, callers: @callers)
      @heat = @repository.git_commits && WoodsMap::PathHeat.new(@repository.git_commits)
      @concern_paths = WoodsMap::UnitPaths.concern_files(@repository, @unit)
      @outline = WoodsMap::Outline.new(@unit, lifecycle: @lifecycle, concern_methods: concern_methods(@unit),
                                              callers: @callers, links: outline_links(@unit))
      @cards = WoodsMap::HoverCard.for(@repository, @code.linked_targets)
    end

    # The Passage's callback ladder and presenter. Only a write the published
    # action flow names is linked to the action (@ladder_linked); any other
    # ladder is a related lifecycle.
    def load_ladder
      @ladder_model = @passage.ladder_model
      @ladder = @ladder_model && lifecycle_for(@ladder_model)
      @ladder_event = ladder_event(@ladder)
      @ladder_linked = @ladder && WoodsMap::ActionWrite.published?(@repository, @passage, @ladder_model, @ladder_event)
      @passage_view = WoodsMap::PassagePresenter.new(
        @passage, repository: @repository, identifier: @page.identifier,
                  ladder: @ladder, ladder_model: @ladder_model,
                  ladder_event: @ladder_event, ladder_linked: @ladder_linked
      )
    end

    # The ladder's event: ?event= when valid, else the one the action implies, else the first chain.
    def ladder_event(ladder)
      return nil unless ladder

      requested = params[:event] if WoodsMap::Lifecycle::EVENTS.include?(params[:event])
      requested || @passage.ladder_event || ladder.chains.keys.first || 'create'
    end
  end
end
