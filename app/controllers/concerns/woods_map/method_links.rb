# frozen_string_literal: true

module WoodsMap
  # Links from a method table entry (W-2) to the line that defines it: an
  # anchor on this page for the unit's own methods, the concern's page for a
  # method an inlined concern owns, at the concern's own line.
  module MethodLinks
    extend ActiveSupport::Concern

    private

    def code_view(unit, lens, lifecycle, callers: {})
      WoodsMap::CodeView.new(unit, lens: lens, references: WoodsMap::References.new(@repository, unit),
                                   marginalia: WoodsMap::Marginalia.new(unit, lifecycle: lifecycle, table: @page.table,
                                                                              repository: @repository),
                                   unit_path: lambda { |identifier, type|
                                     woods_map.unit_path(type: type, identifier: identifier)
                                   }, callers: callers, repository: @repository)
    end

    # @param unit [Hash]
    # @return [Hash{Symbol => #call}] link resolvers for {WoodsMap::Outline}
    def outline_links(unit)
      { method: method_href(unit), definition: definition_href(unit), association: association_href,
        callback: callback_href(unit), template: template_href, helper: helper_href }
    end

    # @param unit [Hash]
    # @return [Proc] method table entry => URL, or nil when no line is placeable
    def method_href(unit)
      lambda do |entry|
        next own_method_href(unit, entry) if entry['owner'] == unit['identifier']

        concern_method_href(entry)
      rescue IOError
        nil
      end
    end

    # @param unit [Hash]
    # @return [Proc] published file and file line => URL, or nil when the file has no typed owner
    def definition_href(unit)
      lambda do |file, line|
        next unless file.is_a?(String) && line.is_a?(Integer)
        next "#L#{line}" if file == unit['file_path']

        owner = @repository.file_owner(file)
        woods_map.unit_path(type: owner['type'], identifier: owner['identifier'], anchor: "L#{line}") if owner
      end
    end

    # @return [Proc] an association's target class name => the model's URL, or nil when the generation has no such model
    def association_href
      lambda do |target|
        next unless target.is_a?(String) && target.present?
        next unless @repository.graph_node(target, type: 'model') || @repository.unit(target, type: 'model')

        woods_map.unit_path(type: 'model', identifier: target)
      end
    end

    # @param unit [Hash]
    # @return [Proc] callback filter method name => anchor on this page or concern URL
    def callback_href(unit)
      lambda do |method_name|
        next unless method_name.is_a?(String) && method_name.present?

        target = WoodsMap::MethodLine.new(@repository, unit).call(method_name, kind: 'callback_method')
        next unless target

        if target[:identifier] == unit['identifier'] && target[:type] == unit['type']
          "#L#{target[:line]}"
        else
          woods_map.unit_path(type: target[:type], identifier: target[:identifier], anchor: "L#{target[:line]}")
        end
      end
    end

    # @return [Proc] a view partial or template name => its unit URL, when indexed
    def template_href
      lambda do |name|
        next unless name.is_a?(String) && name.present?

        match = [@repository.graph_node(name, type: 'view_template') && name,
                 @repository.graph_node("#{name}.html.erb", type: 'view_template') && "#{name}.html.erb"].compact.first
        woods_map.unit_path(type: 'view_template', identifier: match) if match
      end
    end

    # @return [Proc] a helper module name => its unit URL, when indexed
    def helper_href
      lambda do |name|
        next unless name.is_a?(String) && name.present?
        next unless @repository.graph_node(name, type: 'helper') || @repository.unit(name, type: 'helper')

        woods_map.unit_path(type: 'helper', identifier: name)
      end
    end

    def own_method_href(unit, entry)
      line = entry['line'].is_a?(Integer) && WoodsMap::References.file_line(unit, entry['line'])
      "#L#{line}" if line
    end

    def concern_method_href(entry)
      return if entry['candidate']

      concern = @repository.unit(entry['owner'].to_s, type: 'concern')
      return unless concern

      own = Array(concern.dig('metadata', 'methods')).find do |method|
        method.is_a?(Hash) && !method['candidate'] &&
          method.values_at('name', 'kind') == entry.values_at('name', 'kind') &&
          method['owner'] == concern['identifier'] && method['line'].is_a?(Integer)
      end
      line = own && WoodsMap::References.file_line(concern, own['line'])
      woods_map.unit_path(type: 'concern', identifier: concern['identifier'], anchor: "L#{line}") if line
    end
  end
end
