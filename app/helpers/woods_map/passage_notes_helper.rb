# frozen_string_literal: true

module WoodsMap
  # Calm advisory limit notes for the Request flow tab (#206).
  module PassageNotesHelper
    # @param view [WoodsMap::PassagePresenter]
    # @return [Array<Array>] +[title, body]+ pairs
    def passage_info_notes(view)
      notes = []
      notes << passage_unverified_ivars_note(view) if view.flags.nil?
      notes << passage_incomplete_coverage_note(view) unless view.coverage_complete?
      notes << passage_unverified_keys_note(view) if view.unverified_keys.any?
      locals_note = passage_locals_note(view)
      notes << locals_note if locals_note
      notes << passage_conditional_filters_note if view.multiple_conditional_filters?
      notes
    end

    private

    def passage_conditional_filters_note
      ['Multiple conditional filters.',
       'Woods checks each condition on its own and does not verify whether they run together.']
    end

    def passage_unverified_ivars_note(view)
      mentions = view.ivars.any? ? passage_ivar_list(view.ivars) : 'no @variables'
      ['Woods did not check @variables for this action.',
       safe_join(['This snapshot has no assignment data for this action and its filters. ',
                  'Templates mention ', mentions, '.'])]
    end

    def passage_incomplete_coverage_note(view)
      parts = []
      if view.missing_template_facts.any?
        parts << "No @variable facts or full partial chains for #{view.missing_template_facts.join(', ')}. "
      end
      if view.unresolved_renders.any?
        items = view.unresolved_renders.map do |u|
          safe_join([u.render_target? ? 'render target ' : 'partial ', passage_unresolved_text(u)])
        end
        parts << safe_join(['Woods cannot resolve ', safe_join(items, ', '), '.'])
      end
      ['Woods did not check every template.', safe_join(parts)]
    end

    def passage_unverified_keys_note(view)
      entries = view.unverified_keys.map { |keys, model| safe_join([passage_ivar_list(keys), " for #{model}"]) }
      title = safe_join(['Woods could not verify ', safe_join(entries, ' and '), '.'])
      body = safe_join(['Woods does not index writers from ', tag.code('has_secure_password'),
                        ', the attribute API, nested attributes or modules. These keys are not warnings. ',
                        layer_chip(WoodsMap::PermittedAttributes::WRITERS_ITEM)])
      [title, body]
    end

    def passage_locals_note(view)
      if view.partials_shown? && !view.locals.published?
        ['Woods did not check partial locals.',
         safe_join(['This snapshot does not record which locals a partial reads, or which locals a template passes. ',
                    layer_chip(WoodsMap::Passage::LOCALS_ITEM)])]
      elsif view.locals.unchecked.any?
        count = view.locals.unchecked.size
        ["Woods did not check locals for #{count} #{'render'.pluralize(count)}.",
         safe_join(view.locals.unchecked.map { |u| "#{u.partial} from #{u.from}, #{u.why}" }, ', ')]
      end
    end
  end
end
