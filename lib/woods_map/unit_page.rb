# frozen_string_literal: true

module WoodsMap
  # What every tab of a unit page shares (C5-Chrome): the title block, the
  # breadcrumbs, the tabs with one count each and the facts tiles, derived
  # from the unit and the graph of the pinned generation.
  class UnitPage
    TYPE_LABELS = {
      'model' => 'model', 'controller' => 'controller', 'view_template' => 'view template', 'job' => 'job',
      'mailer' => 'mailer', 'service' => 'service', 'concern' => 'concern', 'serializer' => 'serializer',
      'database_table' => 'table', 'route' => 'route', 'migration' => 'migration', 'component' => 'component',
      'view_component' => 'view component', 'poro' => 'plain Ruby object', 'rails_source' => 'framework source'
    }.freeze

    # Tabs by unit type; every type gets Code, Graph and History.
    TABS = {
      'model' => %w[code schema lifecycle graph history],
      'database_table' => %w[schema graph],
      'controller' => %w[code routes passage lifecycle graph history],
      'mailer' => %w[code passage lifecycle graph history],
      'job' => %w[code lifecycle graph history]
    }.freeze
    DEFAULT_TABS = %w[code graph history].freeze

    # Dependency labels grouped the way the Depends-on tile reads them.
    DEPENDENCY_GROUPS = {
      'belongs_to' => 'belongs_to', 'has_many' => 'has_many', 'has_one' => 'has_one',
      'has_and_belongs_to_many' => 'habtm', 'through' => 'through', 'include' => 'include',
      'job_enqueue' => 'enqueue', 'render' => 'render', 'view_render' => 'render', 'code_reference' => 'references',
      'redirect_to' => 'redirect', 'link_to' => 'link', 'form_action' => 'form', 'route_dispatch' => 'route',
      'test_coverage' => 'tests', 'mailer_call' => 'mail'
    }.freeze

    # @param repository [WoodsMap::Repository]
    # @param unit [Hash]
    def initialize(repository, unit)
      @repository = repository
      @unit = unit
      @metadata = unit['metadata'] || {}
    end

    attr_reader :unit

    # @return [String]
    def identifier = @unit['identifier'].to_s

    # @return [String] the singular unit type
    def type = @unit['type'].to_s

    # @return [String] what the unit is, for the subtitle: "model, table posts"
    def subtitle
      label = TYPE_LABELS.fetch(type) { type.tr('_', ' ') }
      [label, subtitle_detail].compact.join(', ')
    end

    # @return [String, nil] the unit's file, relative to the application root
    def path = @unit['file_path']

    # @return [Array<Array(String, String)>] breadcrumb labels and types
    def crumbs = [['units', nil], [type.pluralize.tr('_', ' '), type], [identifier, :current]]

    # @return [Array<String>] the tab keys this type shows
    def tabs = TABS.fetch(type, DEFAULT_TABS)

    # Woods' lines of code: lines that are neither blank nor a comment, as
    # its extractors count them (`metadata.loc`). The code view's header
    # names the file's full line count beside it.
    #
    # @return [Integer, nil]
    def loc = @metadata['loc']

    # The count each tab shows (C5: one count per tab).
    #
    # @param tab [String]
    # @return [String, Integer, nil]
    def tab_count(tab)
      case tab
      when 'code' then loc && "#{loc} loc"
      when 'schema' then column_count
      when 'passage' then Array(@metadata['actions']).size.nonzero?
      when 'routes' then routes_count
      when 'lifecycle' then lifecycle_count
      when 'graph' then graph_count
      when 'history' then @metadata.dig('git', 'commit_count')
      end
    end

    # The Graph tab's count: distinct units that use this one plus distinct units it uses, the
    # same two numbers the facts line shows ("used by 9 · depends on 7" is 16), never raw edges.
    #
    # @return [Integer, nil]
    def graph_count
      (dependents.pluck('source').uniq.size + dependencies.pluck('target').uniq.size).nonzero?
    end

    # @return [Array<Hash>] typed forward edges
    def dependencies = Array(@unit['dependencies'])

    # @return [Array<Hash>] reverse edges with their mechanism, from the graph
    def dependents
      Array(@repository.graph.dig('reverse_via', identifier)).presence ||
        Array(@unit['dependents']).map { |d| { 'source' => d['identifier'], 'source_type' => d['type'], 'via' => nil } }
    end

    # @return [Array<Array(String, String)>] distinct direct subclasses [identifier, type] via inheritance
    def subclasses
      @subclasses ||= dependents
                      .select { |d| d['via'].to_s == 'inheritance' }
                      .map { |d| [d['source'], d['source_type'].to_s] }
                      .uniq
                      .sort_by(&:first)
    end

    # @return [Boolean] whether this model is an abstract ActiveRecord base class
    def abstract_model? = type == 'model' && @metadata['abstract_class'] == true

    # The facts line under the title: what the unit is, its table or other
    # detail, its edges and its history, each with where it links. It takes
    # the subtitle's place; the facts tiles move into the #relations
    # disclosure, off the path to the code.
    #
    # @return [Array<Hash>] items with :text and :target (a tab key, :relations or nil)
    def facts_line
      used = dependents.pluck('source').uniq.size
      uses = dependencies.pluck('target').uniq.size
      [{ text: TYPE_LABELS.fetch(type) { type.tr('_', ' ') } },
       subtitle_detail && { text: subtitle_detail.delete_prefix('table '), target: fact_tab('schema') },
       { text: "used by #{used} · depends on #{uses}", target: fact_tab('graph') },
       history_fact && { text: history_fact, target: fact_tab('history') }].compact
    end

    # The unit's own structural metadata tile (Template, Table, Job, Mailer,
    # Concern, Serializer), excluding relationship and history tiles that have
    # their own dedicated tabs.
    #
    # @return [Hash, nil]
    def fact_tile = UnitFacts.new(@unit).tile || table_tile

    # @return [Array<Hash>] Used by / Depends on tiles rendered below the Code view
    def edge_tiles
      EdgeTiles.new(dependents: dependents, dependencies: dependencies, owner_type: type)
               .then { |e| [e.used_by, e.depends_on].compact }
    end

    # @return [Array<Hash>] structural metadata plus Used by / Depends on
    def code_tiles = [fact_tile, *edge_tiles].compact

    # @return [Array<Hash>] the facts tiles (eyebrow, rows)
    def tiles = code_tiles + [history_tile].compact

    # @return [Hash, nil] the database table unit behind a model
    def table
      name = @metadata['table_name']
      return nil unless name

      @table ||= @repository.unit("table:#{name}", type: 'database_table')
    end

    private

    def routes_count = RoutesView.count_for(@repository, @unit).nonzero?

    def fact_tab(tab) = tabs.include?(tab) ? tab : nil

    def history_fact
      git = @metadata['git'].to_h
      commits = git['commit_count']
      [commits && "#{commits} #{'commit'.pluralize(commits)}", git['change_frequency']].compact.join(' · ').presence
    end

    def lifecycle_count
      return (type == 'job' ? 1 : Array(@metadata['actions']).size.nonzero?) if EntryLifecycle.applies?(type)

      Array(@metadata['callbacks']).count { |cb| !cb['filter'].to_s.match?(Lifecycle::INTERNAL) }.nonzero? ||
        Array(@metadata['filters']).size.nonzero?
    end

    def table_tile
      return nil unless type == 'model' && @metadata['table_name']

      indexes = Array(table&.dig('metadata', 'indexes')).size
      fks = Array(table&.dig('metadata', 'foreign_keys'))
      cols = [column_count, "#{indexes} #{'index'.pluralize(indexes)}"].compact.join(', ')
      { eyebrow: 'Table', rows: [
        ['name', { link: ["table:#{@metadata['table_name']}", 'database_table', @metadata['table_name']] }],
        ['columns', cols],
        ['FK', fks.any? ? fks.map { |fk| "#{fk['column']} → #{fk['to_table']}" }.join(', ') : 'none'],
        ['source', { layer: 'model metadata' }]
      ] }
    end

    def subtitle_detail
      case type
      when 'model' then model_subtitle
      when 'controller' then controller_subtitle
      when 'view_template'
        [@metadata['template_engine'], (@metadata['is_partial'] ? 'partial' : nil)].compact.join(', ')
      when 'job' then @metadata['queue'] && "queue #{@metadata['queue']}"
      when 'database_table' then column_count && "#{column_count} #{'column'.pluralize(column_count)}"
      end
    end

    def model_subtitle
      return @metadata['table_name'] && "table #{@metadata['table_name']}" unless abstract_model?

      subclasses.any? ? "abstract base class · #{pluralize_subclasses}" : 'abstract base class'
    end

    def controller_subtitle
      actions = Array(@metadata['actions']).size
      actions.zero? && subclasses.any? ? "base controller · #{pluralize_subclasses}" : "#{actions} actions"
    end

    def pluralize_subclasses = "#{subclasses.size} #{'subclass'.pluralize(subclasses.size)}"

    def column_count
      sources = [@metadata, table&.dig('metadata')].compact
      sources.filter_map do |meta|
        meta['column_count'] || array_count(meta['columns']) || array_count(meta['column_names'])
      end.first
    end

    def array_count(value) = (value.size.nonzero? if value.is_a?(Array))

    def history_tile = HistoryTile.new(@repository, @unit).tile
  end
end
