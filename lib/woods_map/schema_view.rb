# frozen_string_literal: true

module WoodsMap
  # The Schema tab (B6-Schema): associations with their keys and whether the
  # database enforces them, the columns with their indexes, and the database
  # facts the schema and the graph analysis prove.
  class SchemaView
    Association = Struct.new(:macro, :name, :target, :options, :foreign_key, :enforced, :finding, :polymorphic,
                             keyword_init: true)
    Column = Struct.new(:name, :type, :null, :default, :index, :written_by, keyword_init: true)

    # ER table budget (R-4): above it the panel names the budget and keeps
    # the text, rather than drawing a diagram nobody can read.
    TABLE_BUDGET = 40

    # The Schema tab of a unit in one generation, its far tables read from the graph.
    #
    # @param repository [Repository]
    # @param unit [Hash]
    # @param table [Hash, nil]
    # @return [SchemaView]
    def self.for(repository, unit, table: nil)
      lookup = ->(name) { repository.unit("table:#{name}", type: 'database_table') }
      new(unit, table: table, graph_analysis: repository.graph_analysis, tables: repository.model_tables,
                repository: repository, table_lookup: lookup)
    end

    # @param unit [Hash] a model or database_table unit
    # @param table [Hash, nil] the database_table unit behind a model
    # @param graph_analysis [Hash]
    # @param tables [Hash{String => String}] model identifier => its table, from
    #   the graph nodes' `table`, so an association's far side is the table the
    #   model reads rather than a guess from its name
    # @param repository [Repository, nil] when given, the ER text comes from Woods' builder (woods#826)
    # @param table_lookup [#call, nil] table name => its database_table unit,
    #   read now for the far side of has_many and has_one
    def initialize(unit, table: nil, graph_analysis: {}, tables: {}, repository: nil, table_lookup: nil) # rubocop:disable Metrics/ParameterLists
      @unit = unit
      @repository = repository
      @tables = tables
      @metadata = unit['metadata'] || {}
      @table = table
      @table_metadata = (table || (unit['type'] == 'database_table' ? unit : nil))&.dig('metadata') || {}
      @analysis = graph_analysis
      @incoming = IncomingForeignKeys.new(table_name, table_lookup, incoming_assocs.map { |a| target_table(a) })
    end

    # @return [SchemaClassDiagram] the class diagram of the same model
    def class_diagram = @class_diagram ||= SchemaClassDiagram.new(@unit)

    # @return [Boolean] whether this model is an abstract ActiveRecord base class (no table by design)
    def abstract? = @metadata['abstract_class'] == true

    def table_unit? = @unit['type'] == 'database_table'

    # @return [String, nil]
    def table_name
      return nil if abstract?

      @metadata['table_name'].presence || @table_metadata['table_name'].presence ||
        (@unit['type'] == 'database_table' ? @unit['identifier'].to_s.delete_prefix('table:').presence : nil)
    end

    # @return [Array<Association>]
    def associations
      owner = table_unit? && @repository ? SchemaNavigation.new(@repository).owning_model_for(@unit) : @unit
      Array(owner&.dig('metadata', 'associations')).map do |a|
        fk = a['through'] ? nil : a['foreign_key']
        Association.new(macro: "#{a['type']} :#{a['name']}", name: a['name'], target: a['target'],
                        options: options_text(a), foreign_key: fk && key_text(a, fk),
                        polymorphic: owning?(a) && a['polymorphic'],
                        enforced: enforcement(a, fk), finding: DeleteFinding.text(a, key: published_key(a)))
      end
    end

    # @return [Array<Column>]
    def columns
      Array(@metadata['columns'].presence || @table_metadata['columns']).map do |c|
        Column.new(name: c['name'], type: c['type'] || c['sql_type'], null: c['null'] == false ? 'no' : 'yes',
                   default: ColumnDefault.text(c), index: index_for(c['name']), written_by: writers[c['name'].to_s])
      end
    end

    # @return [Boolean] whether the unit publishes its callbacks, so an empty writer list is a finding
    def callbacks_published? = @metadata['callbacks'].is_a?(Array)

    # @return [Array<Hash>] the indexes of the table
    def indexes = Array(@table_metadata['indexes'])

    # @return [Array<Array(String, String, String)>] fact, value, source
    def facts
      return [['abstract base class', 'no database table by design', 'model metadata']] if abstract?

      [
        ['association without FK', join_or_none(unenforced), 'associations ∖ foreign_keys'],
        ['FK without association', join_or_none(orphan_keys), 'foreign_keys ∖ associations'],
        ['cross-database', join_or_none(cross_database, "none, all on #{@metadata['database'] || 'primary'}"),
         'from_db / to_db'],
        ['unmodelled tables', join_or_none(unmodelled), 'graph_analysis.unmodelled_tables']
      ]
    end

    # Mermaid erDiagram text for this table and one hop of associations. The
    # table is declared first, so a model without associations still draws.
    # Woods' own builder draws it when the loaded Woods has one (woods#826).
    #
    # @return [String, nil]
    def mermaid = abstract? ? nil : (WoodsDiagrams.schema(@repository, @unit) || local_mermaid)

    # The map's own ER text, for a Woods without the diagram builders.
    #
    # @return [String]
    def local_mermaid
      lines = ['erDiagram']
      lines << "  #{entity(table_name)}" if table_name.present?
      lines.concat(er_edges) if table_name.present?
      lines.join("\n")
    end

    # @return [Integer] distinct tables the ER diagram draws, this one included
    def table_count
      # compact_blank arrived in Rails 6.1; the engine's floor is 6.0.
      WoodsDiagrams.schema_table_count(@repository, @unit) ||
        ([table_name] + er_targets).reject(&:blank?).uniq.size # rubocop:disable Rails/CompactBlank
    end

    # @return [Boolean] whether the ER diagram would exceed {TABLE_BUDGET}
    def over_budget? = table_count > TABLE_BUDGET

    # @return [String, nil] why the diagram is not drawn, nil within the budget
    def refusal = ("#{table_count} tables is over the ER budget of #{TABLE_BUDGET}" if over_budget?)

    private

    # The far table of an association: the target model's published table,
    # else Rails' default for the name (`ActiveStorage::Attachment` reads
    # `active_storage_attachments`, not `active_storage/attachments`).
    def target_table(assoc)
      target = assoc['target'].to_s
      @tables[target].presence || target.tableize.tr('/', '_')
    end

    def er_assocs = Array(@metadata['associations']).reject { |a| a['through'] || (a['polymorphic'] && owning?(a)) }

    def er_targets = table_unit? ? foreign_keys.pluck('to_table') : er_assocs.map { |a| target_table(a) }

    def er_edges
      return foreign_key_edges if table_unit?

      er_assocs.map do |a|
        card = a['type'].to_s.start_with?('belongs_to') ? '}o--||' : '||--o{'
        "  #{entity(table_name)} #{card} #{entity(target_table(a))} : \"#{a['name']}\""
      end
    end

    def foreign_key_edges
      foreign_keys.filter_map do |fk|
        "  #{entity(table_name)} }o--|| #{entity(fk['to_table'])} : \"#{fk['column']}\"" if fk['to_table'].present?
      end
    end

    def entity(name) = "\"#{name.to_s.tr('"', "'")}\""

    def options_text(assoc)
      opts = (assoc['options'] || {}).map { |k, v| "#{k}: #{v.inspect}" }
      opts << "through: :#{assoc['through']}" if assoc['through']
      opts << "as: :#{assoc['polymorphic']}" if assoc['polymorphic'].is_a?(String)
      opts.join(', ')
    end

    def key_text(assoc, key) = "#{owning?(assoc) ? table_name : target_table(assoc)}.#{key}"

    def enforcement(assoc, key)
      return 'via join' if assoc['through']
      return 'none' if assoc['polymorphic'] || (key.nil? && owning?(assoc))
      return @incoming.state(target_table(assoc), key) unless owning?(assoc)

      foreign_keys.find { |fkey| fkey['column'].to_s == key.to_s } ? '✓ enforced' : 'none'
    end

    def owning?(assoc) = assoc['type'].to_s == 'belongs_to'

    def incoming_assocs = Array(@metadata['associations']).reject { |a| a['through'] || a['polymorphic'] || owning?(a) }

    def foreign_keys = Array(@table_metadata['foreign_keys'].presence || @metadata['foreign_keys'])

    def published_key(assoc)
      column = assoc['foreign_key']
      return if column.blank?
      return @incoming.key_for(target_table(assoc), column) unless owning?(assoc)

      foreign_keys.find { |fkey| fkey['column'].to_s == column.to_s }
    end

    def index_for(column)
      hits = indexes.select { |i| Array(i['columns']).include?(column) }
      return 'PK' if column.to_s == (@metadata['primary_key'] || @table_metadata['primary_key'] || 'id').to_s

      hits.map { |i| i['unique'] ? "#{i['name']}, unique" : i['name'] }.join('; ').presence
    end

    def writers
      @writers ||= Array(@metadata['callbacks']).each_with_object(Hash.new { |h, k| h[k] = [] }) do |cb, map|
        Array(cb.dig('side_effects', 'columns_written')).each do |col|
          map[col.to_s] << "#{cb['type']} :#{cb['filter']}"
        end
      end
    end

    def unenforced
      missing = Array(@metadata['associations']).select do |a|
        a['type'].to_s == 'belongs_to' && enforcement(a, a['foreign_key']) == 'none'
      end
      missing.map { |a| "#{table_name}.#{a['foreign_key']}#{' (polymorphic)' if a['polymorphic']}" }
    end

    def orphan_keys
      columns_with_assoc = Array(@metadata['associations']).map { |a| a['foreign_key'].to_s }
      orphans = foreign_keys.reject { |fkey| columns_with_assoc.include?(fkey['column'].to_s) }
      orphans.map { |fkey| "#{fkey['column']} → #{fkey['to_table']}" }
    end

    def cross_database
      Array(@metadata['associations']).select { |a| a['from_db'] && a['to_db'] && a['from_db'] != a['to_db'] }
                                      .map { |a| "#{a['name']}: #{a['from_db']} → #{a['to_db']}" }
    end

    def unmodelled = Array(@analysis['unmodelled_tables']).map { |t| t.is_a?(Hash) ? t['table'] || t['name'] : t.to_s }

    def join_or_none(list, empty = 'none') = list.any? ? list.join(', ') : empty
  end
end
