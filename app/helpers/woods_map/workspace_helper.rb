# frozen_string_literal: true

module WoodsMap
  # The unit workspace header (Pillar 4): the linked facts line that replaced the subtitle and
  # the facts tiles' band above the code.
  module WorkspaceHelper
    # The facts line under a unit's title: each fact links where it leads (the
    # Schema or History tab, or the #relations disclosure), plain otherwise.
    #
    # @param page [WoodsMap::UnitPage]
    # @return [ActiveSupport::SafeBuffer]
    def unit_facts_line(page)
      items = page.facts_line.map do |item|
        href = item[:target] == :relations ? '#relations' : (item[:target] && tab_path(page, item[:target]))
        href ? link_to(item[:text], href) : tag.span(item[:text])
      end
      safe_join(items, tag.span(' · ', class: 'sep', 'aria-hidden': 'true'))
    end
  end
end
