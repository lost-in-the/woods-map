# frozen_string_literal: true

module WoodsMap
  # Warning AlertRow items for the Request flow tab (#206).
  module PassageWarningsHelper
    # @param view [WoodsMap::PassagePresenter]
    # @param page [WoodsMap::UnitPage]
    # @param action_href [String, nil]
    # @return [Array<Hash>]
    def passage_warnings(view, page, action_href)
      passage_ivar_warnings(view, page, action_href) +
        passage_param_warnings(view, action_href) +
        passage_local_warnings(view) +
        passage_flow_gap_warning(view)
    end

    private

    def passage_ivar_warnings(view, page, action_href)
      Array(view.flags).map do |f|
        url = woods_map.unit_path(type: 'view_template', identifier: f.template)
        open_action = link_to('Open action', action_href, class: 'btn') if action_href
        { kind: :warn, label: 'Unset @variable',
          title: safe_join([tag.code(f.ivar), ' is used in ',
                            unit_link(f.template, 'view_template'), ' without being set']),
          meta: "Woods found no assignment in #{page.identifier}##{view.passage.action} or its filters.",
          actions: [link_to('Open view', url, class: 'btn'), open_action] }
      end
    end

    def passage_param_warnings(view, action_href)
      view.param_flags.map do |key, model|
        pa = view.param_owners[key]
        read = view.facts&.params(view.passage.action)&.find { |r| r['via'] == pa&.method_name && r['line'] }
        { kind: :failed, label: 'Mismatch',
          title: safe_join([tag.code(key), ' is permitted, but ', unit_link(model, 'model'),
                            ' has no ', tag.code("#{key}="), ' writer']),
          meta: safe_join(['Mass assignment will raise ', tag.code('ActiveModel::UnknownAttributeError'),
                           ' unless the action removes this key first.']),
          actions: passage_param_warning_actions(read, pa, model, action_href) }
      end
    end

    def passage_param_warning_actions(read, permitted, model, action_href)
      read_href = read && code_line_href(read['file'], read['line'])
      model_url = woods_map.unit_path(type: 'model', identifier: model)
      [(link_to("Open L#{read['line']}", read_href, class: 'btn') if read_href),
       (link_to('Open model', model_url, class: 'btn') if permitted&.model),
       (link_to('Open action', action_href, class: 'btn') if action_href && !read_href)]
    end

    def passage_local_warnings(view)
      view.local_flags.map do |f|
        partial_url = woods_map.unit_path(type: 'view_template', identifier: f.partial)
        line_url = woods_map.unit_path(type: 'view_template', identifier: f.from, anchor: "L#{f.line}") if f.line
        open_line = link_to("Open L#{f.line}", line_url, class: 'btn') if line_url
        { kind: :warn, label: 'Unused local',
          title: safe_join([tag.code(f.local), ' is passed to ',
                            unit_link(f.partial, 'view_template'), ' but never read']),
          meta: "#{f.from}#{":#{f.line}" if f.line} passes this local. The partial does not read it by name.",
          actions: [link_to('Open partial', partial_url, class: 'btn'), open_line] }
      end
    end

    def passage_flow_gap_warning(view)
      gap = view.flow_gap
      return [] unless gap

      [{ kind: :unknown, label: 'Flow error',
         title: safe_join(['The flow of ', tag.code(gap['entry_point']), ' did not assemble']),
         meta: safe_join(['Woods skipped this flow and recorded the error: ',
                          tag.span(gap['error'].to_s.truncate(90), title: gap['error'].to_s), '.']),
         actions: [] }]
    end
  end
end
