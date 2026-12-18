# frozen_string_literal: true

module WoodsMap
  # Explicit Schema destinations and validated local origin links.
  module SchemaHelper
    # Direct counterpart and local return controls for the Schema tab.
    # @return [ActiveSupport::SafeBuffer, String, nil]
    def schema_counterpart(page, navigation)
      table = navigation.table_for(page.unit)
      return navigation.table_limit(page.unit) unless table

      path = woods_map.unit_schema_path(type: table['type'], identifier: table['identifier'],
                                        origin_type: page.type, origin_identifier: page.identifier,
                                        **schema_navigation_context)
      link_to("Table Schema · #{page.unit.dig('metadata', 'table_name')}", path)
    end

    # Related models stay on Schema, with a typed local association origin.
    # @param association [SchemaView::Association]
    # @return [ActiveSupport::SafeBuffer]
    def schema_related_link(association, page, navigation)
      return tag.span('polymorphic', class: 'dim') if association.polymorphic
      return ERB::Util.html_escape("#{association.target} (Schema identity unavailable)") unless
        (target = navigation.related_for(page.unit, association.name))

      path = woods_map.unit_schema_path(type: 'model', identifier: target['identifier'], origin_type: page.type,
                                        origin_identifier: page.identifier, origin_association: association.name,
                                        **schema_navigation_context)
      link_to("#{target['identifier']} Schema", path)
    end

    # Rebuild a return link from a published typed unit, never from a URL.
    # @return [ActiveSupport::SafeBuffer, nil]
    def schema_origin_link(page, navigation)
      origin = navigation.find(params[:origin_type].to_s, params[:origin_identifier].to_s)
      return unless origin

      association = params[:origin_association].presence
      target = navigation.origin_target(origin, association)
      return unless target&.values_at('identifier', 'type') == page.unit.values_at('identifier', 'type')

      label = association ? "#{origin['identifier']} · #{association}" : "#{origin['identifier']} Schema"
      anchor = "association-#{association}" if association
      path = woods_map.unit_schema_path(type: origin['type'], identifier: origin['identifier'],
                                        anchor: anchor, **schema_navigation_context)
      link_to("Back to #{label}", path)
    end

    # Keep only existing semantic controls, never arbitrary query or browser state.
    # @return [Hash]
    def schema_navigation_context
      { by: (params[:by] if Erd::GROUPINGS.include?(params[:by])),
        columns: (params[:columns] if Erd::COLUMN_MODES.include?(params[:columns])),
        since: current_since&.selector }.compact
    end
  end
end
