# frozen_string_literal: true

module WoodsMap
  # Inline formatting helpers for the Request flow (Passage) tab (#206).
  module PassageHelper
    # @param list [Array<String>]
    # @return [ActiveSupport::SafeBuffer]
    def passage_ivar_list(list)
      safe_join(list.map { |v| tag.span(v, class: 'iv') }, ', ')
    end

    # @param label [String]
    # @param source [String]
    # @return [ActiveSupport::SafeBuffer]
    def passage_source_label(label, source)
      tag.span(label, title: "Source: #{source}")
    end

    # @param fact [Hash]
    # @return [ActiveSupport::SafeBuffer, String]
    def passage_fact_line(fact)
      code_line_link(fact['file'], fact['line'], text: "L#{fact['line']}")
    end

    # @param filter [WoodsMap::PassageFilter]
    # @return [ActiveSupport::SafeBuffer, nil]
    def passage_gem_chip(filter)
      safe_join([' ', layer_chip('gem')]) if filter.gem?
    end

    # @param filter [WoodsMap::PassageFilter]
    # @param view [WoodsMap::PassagePresenter]
    # @return [ActiveSupport::SafeBuffer, String]
    def passage_owner_text(filter, view)
      return '' unless view.resolved? && filter.owner && filter.owner != view.identifier

      safe_join([', from ', filter_owner(filter.owner)])
    end

    # @param filter [WoodsMap::PassageFilter]
    # @param view [WoodsMap::PassagePresenter]
    # @return [ActiveSupport::SafeBuffer]
    def passage_filter_text(filter, view)
      condition = passage_condition_text(filter) if view.resolved?
      scope = filter.scope == 'every action' ? nil : " #{filter.scope}"
      parts = [code_line_link(filter.file, filter.line, text: filter.name),
               passage_gem_chip(filter), scope, passage_owner_text(filter, view), condition]
      safe_join(parts.compact)
    end

    # @param filter [WoodsMap::PassageFilter]
    # @param view [WoodsMap::PassagePresenter]
    # @return [ActiveSupport::SafeBuffer]
    def passage_tile_filter(filter, view)
      cond = view.resolved? && filter.condition ? " #{filter.condition}" : nil
      safe_join([code_line_link(filter.file, filter.line, text: filter.name), cond].compact)
    end

    # @param template [WoodsMap::PassageTemplates::Template]
    # @return [ActiveSupport::SafeBuffer]
    def passage_template_link(template)
      return tag.span(template.identifier, class: 'dim', title: 'not in the index') unless template.unit

      moved = current_since&.change(template.identifier, 'view_template')
      badge = passage_moved_badge(moved)
      link = unit_link(template.identifier, 'view_template', since: (moved ? current_since.selector : nil))
      safe_join([badge, link].compact, ' ')
    end

    # @param unresolved [WoodsMap::PassageTemplates::Unresolved]
    # @return [ActiveSupport::SafeBuffer]
    def passage_unresolved_text(unresolved)
      where = unresolved.render_target? ? " in #{unresolved.where}" : " in #{unresolved.where}, #{unresolved.kind}"
      candidates = (", candidates #{unresolved.candidates.join(', ')}" if unresolved.candidates.any?)
      line_link = (code_line_link(unresolved.file, unresolved.line, text: "L#{unresolved.line}") if unresolved.line)
      safe_join([tag.code(unresolved.name), where, candidates, (' ' if line_link), line_link].compact)
    end

    private

    def passage_condition_text(filter)
      return nil unless filter.condition

      safe_join([' ', filter.condition, ' ', layer_chip('conditional, not evaluated')])
    end

    def passage_moved_badge(moved)
      return nil unless moved

      msg = " #{moved['status']} since gen #{current_since.from_generation}: "
      safe_join([chip(:modified), tag.span(msg, class: 'sr-only')])
    end
  end
end
