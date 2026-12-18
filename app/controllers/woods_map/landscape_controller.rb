# frozen_string_literal: true

module WoodsMap
  # The Landscape (B8-Landscape, B6-Overview; B-21): the system at C4 level 2
  # from container attribution (W-9), its hotspots from graph_analysis.json and
  # its domain clusters (woods#799), all from one pinned generation. The
  # container diagram is also served as Mermaid, Structurizr DSL and LikeC4
  # text, for agents and architecture tools (D-25).
  class LandscapeController < ApplicationController
    TABS = %w[components hotspots domains containers context status].freeze
    APP_TYPE_ORDER = %w[model controller service job mailer concern component view_component view_template
                        helper action_cable_channel graphql_type].freeze
    private_constant :APP_TYPE_ORDER

    prepend_before_action :text_response, only: %i[export diagram]

    def show
      with_repository do |repository|
        load_frame(repository)
        @tab = TABS.include?(params[:tab]) ? params[:tab] : 'components'
        render @tab
      end
    end

    # Plain text of the container diagram: 200 with the text, 422 when the
    # generation has no container attribution to draw from.
    def export
      format = params[:export].to_s
      with_repository do |repository|
        landscape = landscape_for(repository)
        response.headers['X-Woods-Generation'] = repository.generation_number.to_s
        next render_text(:unprocessable_entity, needs_attribution) unless landscape.attributed?

        exporter = WoodsMap::LandscapeExport.new(landscape, generation: repository.generation_number,
                                                            actors: woods_map_config.landscape_actors)
        render_landscape_text(exporter.text_for(format), exporter.filename(format),
                              "#{landscape.system_name} containers")
      end
    end

    # Plain Mermaid text of the Components flowchart (by `group`), the
    # hotspots quadrant or the forward-flow sankey (D-25): 200 with the text,
    # 422 when the generation lacks what that diagram is drawn from.
    def diagram
      with_repository do |repository|
        response.headers['X-Woods-Generation'] = repository.generation_number.to_s
        name = params[:diagram].to_s
        text, missing = diagram_text(repository, name)
        next render_text(:unprocessable_entity, missing) unless text

        render_landscape_text(text, diagram_filename(name), diagram_filename(name).delete_suffix('.mmd').tr('-', ' '))
      end
    end

    private

    # The tab each `landscape/:diagram` text belongs to, for its focus URL.
    DIAGRAM_TABS = { 'quadrant' => 'hotspots', 'sankey' => 'hotspots', 'treemap' => 'hotspots',
                     'mindmap' => 'domains' }.freeze
    private_constant :DIAGRAM_TABS

    # Plain text on `.mmd` (and `.dsl`, `.c4`); the pull-request comment on `.md` (woods-map#76).
    def render_landscape_text(text, filename, name)
      return render_pr_comment(text, name) if pr_comment_request?

      response.headers['Content-Disposition'] = %(inline; filename="#{filename}")
      render plain: "#{text}\n", content_type: 'text/plain'
    end

    # The page a `.md` comment links: the Landscape tab that draws the diagram.
    def mermaid_page_path
      return super unless action_name == 'diagram'

      name = params[:diagram].to_s
      woods_map.landscape_path(tab: DIAGRAM_TABS.fetch(name, name))
    end

    def diagram_text(repository, name)
      case name
      when 'components' then components_text(repository)
      when 'context'
        [WoodsMap::LandscapeContext.new(landscape_for(repository), actors: woods_map_config.landscape_actors).mermaid]
      when 'mindmap' then mindmap_text(repository)
      else hotspots_text(WoodsMap::Hotspots.new(repository, size: params[:size]), name)
      end
    end

    def components_text(repository)
      components = WoodsMap::Components.new(repository, group: params[:group])
      return [nil, limit_message(components.limit)] if components.limit

      diagram = WoodsMap::ComponentsDiagram.new(components, hide_ungrouped: params[:top_level] == '0')
      [diagram.focused? ? diagram.mermaid : components.mermaid]
    end

    def mindmap_text(repository)
      clusters = repository.graph_analysis['domain_clusters']
      return [nil, 'This generation publishes no domain clusters.'] if clusters.blank?

      [WoodsMap::DomainMindmap.new(clusters, system_name: landscape_for(repository).system_name,
                                             weights: repository.graph_analysis['pagerank']).mermaid]
    end

    def hotspots_text(hotspots, name)
      case name
      when 'treemap'
        [hotspots.treemap_mermaid,
         'This generation publishes no source sizes; extract again with a Woods that does.']
      when 'quadrant' then [hotspots.quadrant_mermaid, 'This generation carries no commit counts to weigh churn.']
      else [hotspots.sankey_mermaid, 'No edge runs forward between the layers.']
      end
    end

    def diagram_filename(name)
      group = params[:group].to_s if name == 'components' && WoodsMap::Components::GROUPS.key?(params[:group].to_s)
      "#{['landscape', name, group].compact.join('-')}.mmd"
    end

    def limit_message(limit)
      if limit == :no_packages
        'This generation publishes no Packwerk packages; group by namespace or cluster.'
      else
        'This generation publishes no domain clusters.'
      end
    end

    def load_frame(repository)
      @freshness = repository.freshness
      @files_sheet = true
      @nav = primary_nav(:landscape)
      @landscape = landscape_for(repository)
      @export = WoodsMap::LandscapeExport.new(@landscape, generation: repository.generation_number,
                                                          actors: woods_map_config.landscape_actors)
      @context = WoodsMap::LandscapeContext.new(@landscape, actors: woods_map_config.landscape_actors)
      @hotspots = WoodsMap::Hotspots.new(repository, size: params[:size])
      load_structure(repository)
    end

    def load_structure(repository)
      @clusters = Array(repository.graph_analysis['domain_clusters'])
      @components = WoodsMap::Components.new(repository, group: params[:group])
      @components_diagram = WoodsMap::ComponentsDiagram.new(@components, hide_ungrouped: params[:top_level] == '0')
      load_selected_component
      @status = WoodsMap::LandscapeStatus.new(repository, landscape: @landscape, hotspots: @hotspots,
                                                          components: @components)
      @app_type_counts = application_type_counts(repository)
      @total_units = repository.unit_listing.values.sum(&:size)
    end

    def load_selected_component
      @selected_component_name = params[:component].is_a?(String) ? params[:component].presence : nil
      @selected_component = @components.component_named(@selected_component_name)
      @component_members = @selected_component && WoodsMap::ListPage.new(
        @selected_component.members, params[:page], per: WoodsMap::Components::MEMBERS_PER_PAGE
      )
    end

    def application_type_counts(repository)
      counts = repository.unit_listing.transform_values(&:size).reject do |type, n|
        n.zero? || WoodsMap::Components::EXCLUDED.include?(type)
      end
      counts.sort_by { |type, n| [APP_TYPE_ORDER.index(type) || APP_TYPE_ORDER.size, -n, type] }
    end

    def landscape_for(repository) = WoodsMap::Landscape.new(repository, system_name: woods_map_config.system_name)

    def needs_attribution
      'This generation has no container attribution (metadata.container); ' \
        'extract again with a Woods that publishes it.'
    end

    def text_response
      request.format = :text
      response.headers['Cache-Control'] = 'no-store'
    end

    def render_text(status, message) = render(plain: "#{message}\n", status: status, content_type: 'text/plain')

    def render_unavailable(error)
      return super unless %w[export diagram].include?(action_name)

      render_text(:service_unavailable, 'No published Woods index.')
    end

    def refuse(reason)
      return super unless %w[export diagram].include?(action_name)

      render_text(:forbidden, "Woods Map refused the request (#{reason}).")
    end
  end
end
