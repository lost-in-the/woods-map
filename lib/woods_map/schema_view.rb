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
      projection = SchemaFkIdentity.for(repository)
      lookup = ->(name) { repository.unit("table:#{name}", type: 'database_table') }
      new(unit, table: table, model: SchemaFacts.owning_model_for(repository, unit),
                graph_analysis: repository.graph_analysis, tables: repository.model_tables,
                repository: repository, table_lookup: lookup,
                all_incoming_fks: projection.incoming_fks, fk_projection: projection)
    end

    # @param unit [Hash] a model or database_table unit
    # @param table [Hash, nil] the database_table unit behind a model
    # @param model [Hash, nil] the owning model unit behind a database_table
    # @param graph_analysis [Hash]
    # @param tables [Hash{String => String}] model identifier => its table, from
    #   the graph nodes' `table`, so an association's far side is the table the
    #   model reads rather than a guess from its name
    # @param repository [Repository, nil] when given, the ER text comes from Woods' builder (woods#826)
    # @param table_lookup [#call, nil] table name => its database_table unit,
    #   read now for the far side of has_many and has_one
    # @param all_incoming_fks [Array<SchemaFkIdentity::QualifiedFk, Erd::Relation>] enforced DB FKs
    # @param fk_projection [SchemaFkIdentity::Projection, nil] qualified repository projection
    def initialize(unit, table: nil, model: nil, graph_analysis: {}, tables: {}, repository: nil, # rubocop:disable Metrics/ParameterLists
                   table_lookup: nil, all_incoming_fks: [], fk_projection: nil)
      @unit = unit
      @repository = repository
      @tables = tables
      @metadata = unit['metadata'] || {}
      @model = model
      @table_metadata = metadata_of(table || (table_unit? ? unit : nil))
      @assoc_metadata = metadata_of(model || (table_unit? ? nil : unit))
      @analysis = graph_analysis
      @all_incoming_fks = all_incoming_fks
      @fk_projection = fk_projection
      @incoming = IncomingForeignKeys.new(table_name, table_lookup, incoming_associations.map { |a| target_table(a) })
    end

    # @return [Boolean] whether this page represents a database_table unit rather than a model
    def table_unit? = @unit['type'] == 'database_table'

    # @return [SchemaClassDiagram] the class diagram of the same model
    def class_diagram = @class_diagram ||= SchemaClassDiagram.new(@model || @unit)

    # @return [Boolean] whether this model is an abstract ActiveRecord base class (no table by design)
    def abstract? = @metadata['abstract_class'] == true

    # @return [String, nil]
    def table_name
      return nil if abstract?

      @metadata['table_name'].presence || @table_metadata['table_name'].presence ||
        (table_unit? ? @unit['identifier'].to_s.delete_prefix('table:').presence : nil)
    end

    # @return [Array<Association>]
    def associations = Array(@assoc_metadata['associations']).map { |a| build_association(a) }

    # @return [Array<Column>]
    def columns = Array(@metadata['columns'].presence || @table_metadata['columns']).map { |c| build_column(c) }

    # @return [Boolean] whether the unit publishes its callbacks, so an empty writer list is a finding
    def callbacks_published? = @metadata['callbacks'].is_a?(Array)

    # @return [Array<Hash>] the indexes of the table
    def indexes = Array(@table_metadata['indexes'])

    # @return [Array<Array(String, String, String)>] fact, value, source
    def facts
      return [['abstract base class', 'no database table by design', 'model metadata']] if abstract?

      SchemaFacts.new(table_name: table_name, assoc_metadata: @assoc_metadata, foreign_keys: foreign_keys,
                      analysis: @analysis, unmodelled_table: table_unit? && @model.nil?,
                      database: target_database, all_incoming_fks: @all_incoming_fks, tables: @tables,
                      fk_projection: @fk_projection).rows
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
      (['erDiagram'] + (table_name.present? ? ["  #{entity(table_name)}"] + er_edges : [])).join("\n")
    end

    # @return [Integer] distinct tables the ER diagram draws, this one included
    def table_count
      # compact_blank arrived in Rails 6.1; the engine's floor is 6.0.
      WoodsDiagrams.schema_table_count(@repository, @unit) ||
        ([table_name] + er_associations.map { |a| target_table(a) }).reject(&:blank?).uniq.size # rubocop:disable Rails/CompactBlank
    end

    # @return [Boolean] whether the ER diagram would exceed {TABLE_BUDGET}
    def over_budget? = table_count > TABLE_BUDGET

    # @return [String, nil] why the diagram is not drawn, nil within the budget
    def refusal = ("#{table_count} tables is over the ER budget of #{TABLE_BUDGET}" if over_budget?)

    private

    def metadata_of(record) = record&.dig('metadata') || {}

    def target_database = @metadata['database'].presence || (table_unit? ? nil : @table_metadata['database'].presence)

    def build_association(assoc)
      fk = assoc['through'] ? nil : assoc['foreign_key']
      poly = polymorphic_belongs_to?(assoc)
      Association.new(macro: "#{assoc['type']} :#{assoc['name']}", name: assoc['name'],
                      target: (poly ? nil : assoc['target']), options: options_text(assoc),
                      foreign_key: fk && key_text(assoc, fk), polymorphic: poly,
                      enforced: enforcement(assoc, fk), finding: DeleteFinding.text(assoc, key: published_key(assoc)))
    end

    def build_column(col)
      Column.new(name: col['name'], type: col['type'] || col['sql_type'], null: col['null'] == false ? 'no' : 'yes',
                 default: ColumnDefault.text(col), index: index_for(col['name']), written_by: writers[col['name'].to_s])
    end

    # The far table of an association: the target model's published table,
    # else Rails' default for the name (`ActiveStorage::Attachment` reads
    # `active_storage_attachments`, not `active_storage/attachments`).
    def target_table(assoc)
      target = assoc['target'].to_s
      @tables[target].presence || target.tableize.tr('/', '_')
    end

    def er_associations = Array(@metadata['associations']).reject { |a| a['through'] || polymorphic_belongs_to?(a) }

    def er_edges
      return foreign_key_edges if er_associations.empty?

      er_associations.map do |a|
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
      raw = assoc['options'] || {}
      opts = raw.map { |k, v| "#{k}: #{v.inspect}" }
      opts << "through: :#{assoc['through']}" if assoc['through'] && !raw.key?('through')
      opts << "as: :#{assoc['polymorphic']}" if assoc['polymorphic'].is_a?(String) && !raw.key?('as')
      opts.join(', ')
    end

    def key_text(assoc, key)
      if polymorphic_belongs_to?(assoc)
        return "#{table_name}.#{key} + #{assoc['foreign_type'].presence || key.to_s.sub(/_id\z/, '_type')}"
      end

      owning?(assoc) ? "#{table_name}.#{key}" : "#{target_table(assoc)}.#{key}"
    end

    def polymorphic_belongs_to?(assoc) = owning?(assoc) && assoc['polymorphic'].present?

    def cross_db?(assoc) = assoc['from_db'].present? && assoc['to_db'].present? && assoc['from_db'] != assoc['to_db']

    def enforcement(assoc, key)
      if cross_db?(assoc)
        return "cross-database (#{assoc['from_db']} → #{assoc['to_db']})#{', disable_joins needed' if assoc['through']}"
      end
      return 'via join' if assoc['through']
      return 'none' if assoc['polymorphic'] || (key.nil? && owning?(assoc))
      return @incoming.state(target_table(assoc), key) unless owning?(assoc)

      foreign_keys.any? { |fkey| fkey['column'].to_s == key.to_s } ? '✓ enforced' : 'none'
    end

    def owning?(assoc) = assoc['type'].to_s == 'belongs_to'

    def incoming_associations
      Array(@assoc_metadata['associations']).reject { |a| a['through'] || a['polymorphic'] || owning?(a) }
    end

    def foreign_keys = Array(@table_metadata['foreign_keys'].presence || @metadata['foreign_keys'])

    def published_key(assoc)
      column = assoc['foreign_key']
      return if column.blank?
      return @incoming.key_for(target_table(assoc), column) unless owning?(assoc)

      foreign_keys.find { |fkey| fkey['column'].to_s == column.to_s }
    end

    def index_for(column)
      return 'PK' if column.to_s == (@metadata['primary_key'] || @table_metadata['primary_key'] || 'id').to_s

      indexes.select { |i| Array(i['columns']).include?(column) }
             .map { |i| SchemaFacts.format_index(i, column) }.join('; ').presence
    end

    def writers
      @writers ||= Array(@metadata['callbacks']).each_with_object(Hash.new { |h, k| h[k] = [] }) do |cb, map|
        Array(cb.dig('side_effects', 'columns_written')).each do |col|
          map[col.to_s] << "#{cb['type']} :#{cb['filter']}"
        end
      end
    end
  end
end
