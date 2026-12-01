# frozen_string_literal: true

module WoodsMap
  # Inline 16px / 1.5px-stroke geometric status icons (CSP-safe inline SVG,
  # never CSS data: masks). Every status pairs shape, word and colour so
  # meaning never rests on hue alone.
  module StatusIconHelper
    # @param kind [Symbol, String] :fresh, :stopped, :failed/:risk, :warn/:mod, :working, :idle, :unknown
    # @param size [Integer] icon box size in px (default 16)
    # @return [ActiveSupport::SafeBuffer]
    def woods_map_status_icon(kind, size: 16)
      tag.svg(safe_join(status_icon_nodes(kind.to_sym)),
              viewBox: '0 0 16 16', width: size, height: size,
              fill: 'none', class: "wm-icon wm-icon-#{kind}", 'aria-hidden': 'true')
    end

    # Diagonal-split 10px pigeon mark (plum over neck green, decorative only).
    #
    # @return [ActiveSupport::SafeBuffer]
    def woods_map_pigeon_mark
      tag.span(class: 'wm-mark', 'aria-hidden': 'true')
    end

    private

    def status_icon_nodes(kind)
      case kind
      when :fresh, :needs_you then fresh_icon_nodes
      when :failed, :risk, :blocking then failed_icon_nodes
      when :stopped then [tag.rect(x: 3, y: 3, width: 10, height: 10, rx: 1.5, fill: 'currentColor')]
      when :warn, :mod, :hot then warn_icon_nodes
      when :working
        [tag.circle(cx: 8, cy: 8, r: 5.5, stroke: 'currentColor', 'stroke-width': 1.5, 'stroke-dasharray': '22 8')]
      when :unknown
        [tag.circle(cx: 8, cy: 8, r: 5.5, stroke: 'currentColor', 'stroke-width': 1.5, 'stroke-dasharray': '3 3')]
      else
        [tag.circle(cx: 8, cy: 8, r: 5.5, stroke: 'currentColor', 'stroke-width': 1.5)]
      end
    end

    def fresh_icon_nodes
      [
        tag.circle(cx: 8, cy: 8, r: 6, fill: 'currentColor'),
        tag.path(d: 'M8 4.8V8.8', stroke: 'var(--bg)', 'stroke-width': 1.6, 'stroke-linecap': 'round'),
        tag.circle(cx: 8, cy: 11.2, r: 0.9, fill: 'var(--bg)')
      ]
    end

    def failed_icon_nodes
      [
        tag.rect(x: 2, y: 2, width: 12, height: 12, rx: 2, stroke: 'currentColor', 'stroke-width': 1.5),
        tag.path(d: 'M5.5 5.5L10.5 10.5M10.5 5.5L5.5 10.5',
                 stroke: 'currentColor', 'stroke-width': 1.5, 'stroke-linecap': 'round')
      ]
    end

    def warn_icon_nodes
      [
        tag.path(d: 'M8 2.4L14.2 13.2H1.8L8 2.4Z',
                 stroke: 'currentColor', 'stroke-width': 1.5, 'stroke-linejoin': 'round'),
        tag.path(d: 'M8 6.4V9.4', stroke: 'currentColor', 'stroke-width': 1.5, 'stroke-linecap': 'round'),
        tag.circle(cx: 8, cy: 11.3, r: 0.75, fill: 'currentColor')
      ]
    end
  end
end
