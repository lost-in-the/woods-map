# frozen_string_literal: true

module WoodsMap
  # Left-rail groups for the Request flow tab (#206).
  module PassageRailHelper
    # @param view [WoodsMap::PassagePresenter]
    # @param _page [WoodsMap::UnitPage]
    # @return [Array<Hash>]
    def passage_rail_groups(view, _page = nil)
      [passage_stages_group(view), passage_also_group(view),
       passage_warnings_rail_group(view), passage_limits_group(view)].compact
    end

    private

    def passage_stages_group(view)
      passage = view.passage
      action_own = if passage.declared
                     "L#{passage.declared['line']}"
                   elsif passage.mailer?
                     'no line in the index'
                   else
                     'inherited'
                   end
      filter_own = "#{view.applying.size} of #{passage.filters.size} #{view.resolved? ? 'apply' : 'declared'}"
      { label: 'stages', count: 6, items: [
        { key: '·', text: 'request', own: passage.request_label },
        { key: '·', text: 'filters', own: filter_own },
        { key: '·', text: 'action', own: action_own, current: true },
        { key: '·', text: 'renders', own: "#{passage.templates.size} #{'template'.pluralize(passage.templates.size)}" },
        { key: '·', text: 'after', own: "#{view.after.size} #{'filter'.pluralize(view.after.size)}" },
        { key: '·', text: 'responds', own: passage.formats.join(', ').presence || 'unknown' }
      ] }
    end

    def passage_also_group(view)
      items = []
      items << { key: '·', text: 'filter matrix', href: '#fm' } if view.filter_matrix_shown?
      if view.ladder
        own = "#{view.ladder_model['identifier']}, #{view.ladder_event}"
        items << { key: '·', text: 'callback ladder', own: own, href: '#cl' }
      end
      { label: 'also here', count: items.size, items: items } if items.any?
    end

    def passage_warnings_rail_group(view)
      return nil unless view.warning_count.positive?

      icon = tag.span('⚑', class: 'flag')
      ivars = Array(view.flags).map do |f|
        { key: icon, text: f.ivar, own: "mentioned in #{f.template}, no recorded assignment" }
      end
      items = ivars +
              view.param_flags.map { |k, m| { key: icon, text: k, own: "permitted, no attribute on #{m}" } } +
              view.local_flags.map { |f| { key: icon, text: f.local, own: "passed to #{f.partial}, never read" } }
      { label: 'warnings', count: view.warning_count, items: items }
    end

    def passage_limits_group(view)
      items = [passage_facts_limit(view), passage_chain_limit(view), passage_writers_limit(view),
               passage_locals_limit(view),
               { key: '·', text: 'This page shows declared code, not a recorded run', own: layer_chip('static') }]
      { label: 'limits', count: view.limits_count, items: items.compact }
    end

    def passage_facts_limit(view)
      text = if view.facts
               'Woods does not trace helper methods that this action calls'
             else
               'This snapshot has no assigns, params or renders per action'
             end
      { key: '·', text: text, own: layer_chip('per-action facts') }
    end

    def passage_chain_limit(view)
      if view.resolved? || view.passage.filters.empty?
        { key: '·', text: 'Woods does not evaluate filter if/unless conditions', own: layer_chip('resolved chain') }
      else
        { key: '·', text: 'This snapshot has no resolved filter chain', own: layer_chip('re-extract') }
      end
    end

    def passage_writers_limit(view)
      return nil if view.writers_known?

      { key: '·', text: 'Woods did not check permitted keys against every model writer',
        own: layer_chip(WoodsMap::PermittedAttributes::WRITERS_ITEM) }
    end

    def passage_locals_limit(view)
      return nil if view.locals.published?

      { key: '·', text: 'Woods did not check partial locals passed and read',
        own: layer_chip(WoodsMap::Passage::LOCALS_ITEM) }
    end
  end
end
