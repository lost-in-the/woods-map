# frozen_string_literal: true

module WoodsMap
  # Uniform 22x12 inline SVG marks for diagram legends (docs/design/LEGEND_STANDARD.md).
  # Every mark uses currentColor with zero inline style attributes (CSP M8).
  module LegendHelper
    STROKE = { stroke: 'currentColor', 'stroke-width': '1.5', fill: 'none' }.freeze

    SHAPES = {
      solid: [[:line, { x1: 1, y1: 6, x2: 21, y2: 6 }]],
      dashed: [[:line, { x1: 1, y1: 6, x2: 21, y2: 6, 'stroke-dasharray': '4 3' }]],
      arrow: [
        [:line, { x1: 1, y1: 6, x2: 19, y2: 6 }],
        [:polyline, { points: '15,2.5 20,6 15,9.5' }]
      ],
      dashed_arrow: [
        [:line, { x1: 1, y1: 6, x2: 18, y2: 6, 'stroke-dasharray': '3.5 2.5' }],
        [:polyline, { points: '15,2.5 20,6 15,9.5' }]
      ],
      inherit: [
        [:line, { x1: 9, y1: 6, x2: 21, y2: 6 }],
        [:polygon, { points: '2,6 9,2.5 9,9.5', 'stroke-width': '1.4' }]
      ],
      include: [
        [:line, { x1: 9, y1: 6, x2: 21, y2: 6, 'stroke-dasharray': '3 2.5' }],
        [:polygon, { points: '2,6 9,2.5 9,9.5', 'stroke-width': '1.4' }]
      ],
      er_one: [
        [:line, { x1: 2, y1: 6, x2: 20, y2: 6 }],
        [:line, { x1: 14, y1: 2, x2: 14, y2: 10 }]
      ],
      er_zero: [
        [:line, { x1: 2, y1: 6, x2: 12, y2: 6 }],
        [:circle, { cx: 15.5, cy: 6, r: 3, 'stroke-width': '1.4' }]
      ],
      er_many: [
        [:line, { x1: 2, y1: 6, x2: 13, y2: 6 }],
        [:polyline, { points: '20,2 13,6 20,10' }],
        [:line, { x1: 13, y1: 6, x2: 20, y2: 6 }]
      ],
      container: [[:rect, { x: 3, y: 2, width: 16, height: 8, rx: 1.5, 'stroke-width': '1.4' }]],
      datastore: [[:rect, { x: 3, y: 2, width: 16, height: 8, rx: 4, 'stroke-width': '1.4' }]],
      external: [
        [:rect, { x: 2, y: 1.5, width: 18, height: 9, rx: 1.5, 'stroke-width': '1.2' }],
        [:rect, { x: 4.5, y: 3.5, width: 13, height: 5, rx: 0.5, 'stroke-width': '1' }]
      ],
      diamond: [[:polygon, { points: '11,1.5 18,6 11,10.5 4,6', 'stroke-width': '1.4' }]],
      initial: [[:circle, { cx: 11, cy: 6, r: 3.5, fill: 'currentColor', stroke: 'none' }]],
      transition: [
        [:line, { x1: 2, y1: 6, x2: 19, y2: 6, 'stroke-width': '1.4' }],
        [:polyline, { points: '15.5,3 19.5,6 15.5,9', 'stroke-width': '1.4' }],
        [:circle, { cx: 7, cy: 6, r: 1.6, fill: 'currentColor', stroke: 'none' }]
      ],
      unknown: [
        [:rect, { x: 3, y: 2, width: 16, height: 8, rx: 1.5, 'stroke-width': '1.3', 'stroke-dasharray': '2.5 2' }],
        [:line, { x1: 6, y1: 9.5, x2: 12, y2: 2.5, 'stroke-width': '1.1' }],
        [:line, { x1: 11, y1: 9.5, x2: 17, y2: 2.5, 'stroke-width': '1.1' }]
      ]
    }.freeze

    # @param kind [Symbol] key of {SHAPES}
    # @return [ActiveSupport::SafeBuffer]
    def legend_mark(kind)
      nodes = SHAPES.fetch(kind.to_sym).map { |el, attrs| tag.public_send(el, **STROKE, **attrs) }
      tag.svg(safe_join(nodes), class: 'lg-svg', width: 22, height: 12, viewBox: '0 0 22 12', 'aria-hidden': 'true')
    end
  end
end
