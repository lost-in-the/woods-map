# frozen_string_literal: true

module WoodsMap
  # The app shell: the activity rail's grouped destinations, the phone
  # bottom nav, and their 16px line icons (inline SVG built with tag
  # helpers, so the strict CSP and Rails/OutputSafety both hold).
  module ShellHelper
    # Rail groups, in reading order, by primary-nav label.
    NAV_GROUPS = [['Explore', %w[Home Units]], ['Understand', %w[Landscape Graph Schema]],
                  ['Change', %w[Impact History Trail]]].freeze

    # The four destinations the phone bottom nav shows; the rest sit in More.
    BOTTOM_NAV = %w[Home Units Impact Trail].freeze

    # One icon per destination and utility, drawn on a 16px grid with a
    # 1.5px stroke. Each entry is [element, attributes].
    SHELL_ICONS = {
      home: [[:path, { d: 'M2.5 7.2 8 2.6l5.5 4.6v6.3h-11Z' }], [:path, { d: 'M6.5 13.5V9.6h3v3.9' }]],
      units: [[:path, { d: 'M2.5 4h11M2.5 8h11M2.5 12h7' }]],
      landscape: [[:path, { d: 'M8 2.5 14 5.5 8 8.5 2 5.5Z' }], [:path, { d: 'm2 8.5 6 3 6-3' }],
                  [:path, { d: 'm2 11.2 6 3 6-3' }]],
      graph: [[:circle, { cx: 4, cy: 4.5, r: 1.8 }], [:circle, { cx: 12, cy: 5.5, r: 1.8 }],
              [:circle, { cx: 7.5, cy: 12, r: 1.8 }], [:path, { d: 'M5.7 4.9 10.2 5.3M5 6l1.6 4.3M11 7.1 8.7 10.5' }]],
      schema: [[:rect, { x: 2.5, y: 3, width: 11, height: 10, rx: 1.5 }], [:path, { d: 'M2.5 6.5h11M6.5 6.5V13' }]],
      impact: [[:circle, { cx: 8, cy: 8, r: 5.5 }], [:circle, { cx: 8, cy: 8, r: 2 }]],
      history: [[:circle, { cx: 8, cy: 8, r: 5.5 }], [:path, { d: 'M8 5v3.2l2.2 1.4' }]],
      trail: [[:circle, { cx: 3.5, cy: 12, r: 1.5 }], [:circle, { cx: 12.5, cy: 4, r: 1.5 }],
              [:path, { d: 'M5 12h3.5a2 2 0 0 0 0-4h-1a2 2 0 0 1 0-4H11' }]],
      more: [[:circle, { cx: 3.5, cy: 8, r: 0.6 }], [:circle, { cx: 8, cy: 8, r: 0.6 }],
             [:circle, { cx: 12.5, cy: 8, r: 0.6 }]],
      files: [[:path, { d: 'M2.5 4.5h11M2.5 8h11M2.5 11.5h11' }]],
      search: [[:circle, { cx: 7, cy: 7, r: 4.2 }], [:path, { d: 'm10.2 10.2 3.3 3.3' }]],
      help: [[:circle, { cx: 8, cy: 8, r: 5.5 }], [:path, { d: 'M6.3 6.4a1.8 1.8 0 1 1 2.5 1.7c-.5.2-.8.6-.8 1.1v.4' }],
             [:circle, { cx: 8, cy: 11.4, r: 0.4 }]],
      guide: [[:path, { d: 'M3 3.5h10v7H7.5L4.5 13v-2.5H3Z' }]],
      display: [[:path, { d: 'M2 13 5.2 3.5h.6L9 13M3.1 10h4.8' }],
                [:path, { d: 'M10.5 9.2a1.9 1.9 0 1 1 0 3.8 1.9 1.9 0 0 1 0-3.8Zm1.9 0V13' }]],
      status: [[:path, { d: 'M2 8h2.5l1.5-4 3 8 1.5-4H14' }]],
      guidelines: [[:rect, { x: 2.5, y: 2.5, width: 4.5, height: 4.5, rx: 1 }],
                   [:rect, { x: 9, y: 2.5, width: 4.5, height: 4.5, rx: 1 }],
                   [:rect, { x: 2.5, y: 9, width: 4.5, height: 4.5, rx: 1 }],
                   [:rect, { x: 9, y: 9, width: 4.5, height: 4.5, rx: 1 }]]
    }.freeze

    # The primary nav with Home first. Home is current on the status page,
    # which is the engine root.
    #
    # @param nav [Array<Array(String, String, Boolean)>, nil] [label, href, current?]
    # @return [Array<Array(String, String, Boolean)>]
    def shell_nav(nav = nil)
      items = Array(nav || primary_nav)
      home = items.none?(&:third) && controller_name == 'status' && action_name == 'show'
      [['Home', woods_map.root_path, home]] + items
    end

    # @param items [Array<Array(String, String, Boolean)>] from #shell_nav
    # @return [Array<Array(String, Array)>] [group name, items] in rail order
    def shell_nav_groups(items)
      by_label = items.index_by(&:first)
      NAV_GROUPS.map { |group, labels| [group, labels.filter_map { |label| by_label[label] }] }
    end

    # @param items [Array<Array(String, String, Boolean)>] from #shell_nav
    # @return [Array(Array, Array)] the bottom-nav items and the More items
    def shell_bottom_nav(items)
      items.partition { |label, _href, _current| BOTTOM_NAV.include?(label) }
    end

    # A decorative 16px line icon; the link or button beside it carries the name.
    #
    # @param name [Symbol, String] a SHELL_ICONS key, or a destination label
    # @param size [Integer]
    # @return [ActiveSupport::SafeBuffer]
    def woods_map_shell_icon(name, size: 16)
      nodes = SHELL_ICONS.fetch(name.to_s.downcase.to_sym).map { |element, attrs| tag.public_send(element, **attrs) }
      tag.svg(safe_join(nodes), viewBox: '0 0 16 16', width: size, height: size, fill: 'none',
                                stroke: 'currentColor', 'stroke-width': 1.5, 'stroke-linecap': 'round',
                                'stroke-linejoin': 'round', class: 'wm-icon wm-shell-icon',
                                'aria-hidden': 'true', focusable: 'false')
    end
  end
end
