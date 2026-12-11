# frozen_string_literal: true

module WoodsMap
  # Action-fact tiles for the Request flow tab (#206).
  module PassageTilesHelper
    # @param view [WoodsMap::PassagePresenter]
    # @param page [WoodsMap::UnitPage]
    # @return [Array<Hash>]
    def passage_fact_tiles(view, page)
      [passage_entry_tile(view, page), passage_filters_tile(view),
       passage_renders_tile(view), passage_warnings_tile(view)]
    end

    private

    def passage_entry_tile(view, page)
      passage = view.passage
      passage.mailer? ? passage_mailer_tile(passage, page) : passage_route_tile(passage)
    end

    def passage_mailer_tile(passage, page)
      meta = passage.unit['metadata'] || {}
      { eyebrow: 'Delivery',
        rows: [['action', "#{page.identifier}.#{passage.action}"],
               ['method', meta['delivery_method'].to_s.presence || empty_value],
               ['from', meta.dig('defaults', 'from').to_s.presence || empty_value],
               ['source', layer_chip('mailer metadata')]] }
    end

    def passage_route_tile(passage)
      verbs = passage.routes.map { |r| "#{r['verb']} #{r['path']}" }
      helpers = passage.routes.filter_map { |r| r['name'] && "#{r['name']}_path" }.join(', ')
      decl = passage.declared
      declared_val = decl ? code_line_link(decl['file'], decl['line'], text: "L#{decl['line']}") : 'inherited'
      { eyebrow: 'Route',
        rows: [['verb', verbs.any? ? safe_join(verbs, tag.br) : 'no route'],
               ['helper', helpers.presence || empty_value], ['declared', declared_val],
               ['source', layer_chip('routes, action_sources')]] }
    end

    def passage_filters_tile(view)
      passage = view.passage
      source = view.resolved? ? 'resolved chain' : 'declared only/except; this generation has no resolved chain'
      skipped_val = view.skipped.any? ? view.skipped.map(&:name).join(', ') : 'none'
      { eyebrow: "Filters, #{view.applying.size} of #{passage.filters.size} #{view.resolved? ? 'apply' : 'declared'}",
        rows: [['before', passage_filter_list(view.before_and_around, view)],
               ['after', passage_filter_list(view.after, view)],
               [view.skipped_label, skipped_val], ['source', layer_chip(source)]] }
    end

    def passage_filter_list(list, view)
      list.any? ? safe_join(list.map { |f| passage_tile_filter(f, view) }, ', ') : 'none'
    end

    def passage_renders_tile(view)
      passage = view.passage
      tpls = view.action_templates.map { |t| passage_template_link(t) }
      parts = view.partials.uniq(&:identifier).map { |t| passage_template_link(t) }
      source = if view.facts
                 'per-action facts'
               elsif passage.mailer?
                 'mailer templates'
               else
                 'view_render edges; per-action renders are not published yet'
               end
      { eyebrow: "Renders #{passage.templates.size}",
        rows: [['template', tpls.any? ? safe_join(tpls, ', ') : 'none in the index'],
               ['partials', parts.any? ? safe_join(parts, ', ') : 'none'],
               ['layout', passage.layout || 'not in the index'], ['source', layer_chip(source)]] }
    end

    def passage_warnings_tile(view)
      eyebrow = if view.flags || view.extra_flags_count.positive?
                  "Warnings #{view.warning_count}#{', incomplete' unless view.coverage_complete?}"
                else
                  'Warnings'
                end
      { eyebrow: eyebrow, rows: passage_extra_flag_rows(view) + passage_ivar_flag_rows(view) }
    end

    def passage_extra_flag_rows(view)
      view.param_flags.map { |k, m| ['param', safe_join([tag.span(k, class: 'iv bad'), ", no attribute on #{m}"])] } +
        view.local_flags.map do |f|
          ['local', safe_join([tag.span(f.local, class: 'iv bad'),
                               ", passed to #{f.partial.delete_suffix('.html.erb')}, never read"])]
        end
    end

    def passage_ivar_flag_rows(view)
      return passage_missing_facts_rows(view) if view.flags.nil?
      return passage_flagged_ivar_rows(view) if view.flags.any?
      return passage_incomplete_flag_rows(view) unless view.coverage_complete?

      [['@variable mentions', view.ivars.any? ? passage_ivar_list(view.ivars) : 'none'],
       ['unmatched mentions', 'none in available facts'], ['rule', 'unset @variable read'],
       ['source', layer_chip('template @variables + per-action facts')]]
    end

    def passage_missing_facts_rows(view)
      [['@variable mentions', view.ivars.any? ? passage_ivar_list(view.ivars) : 'none'],
       ['rule', 'unset @variable read'], ['needs', 'assigns per action and filter'],
       ['source', layer_chip('template @variables')]]
    end

    def passage_flagged_ivar_rows(view)
      rows = view.flags.map do |f|
        ['@variable', safe_join([tag.span(f.ivar, class: 'iv bad'), ', no recorded assignment'])]
      end
      rows + [['rule', 'unset @variable read'], ['source', layer_chip('template @variables + per-action facts')]]
    end

    def passage_incomplete_flag_rows(view)
      needs = if view.unresolved_renders.any?
                'literal render targets, template @variable facts and complete partial chains'
              else
                'template @variable facts and complete partial chains'
              end
      [%w[coverage incomplete], ['needs', needs], ['source', layer_chip('per-action facts')]]
    end
  end
end
