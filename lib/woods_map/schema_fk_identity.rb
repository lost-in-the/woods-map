# frozen_string_literal: true

module WoodsMap
  # Database-qualified foreign-key and model-target identity built directly from
  # raw published +database_table+ and +model+ units, before {Erd} collapses
  # tables by bare name. Missing or duplicate identities fail closed.
  class SchemaFkIdentity
    # One enforced database foreign key with explicit source and target databases.
    QualifiedFk = Struct.new(:from_db, :from_table, :column, :to_db, :to_table, :enforced, keyword_init: true) do
      # @return [String]
      def from = from_table

      # @return [String]
      def to = to_table
    end

    # Resolved database and table identity for one published model.
    ModelTarget = Struct.new(:database, :table_name, keyword_init: true)

    # Immutable per-generation projection used by {SchemaFacts} and {SchemaView}.
    Projection = Struct.new(:incoming_fks, :model_targets, :ambiguous_tables, :multi_database, keyword_init: true) do
      # @return [Boolean]
      def multi_database? = multi_database == true

      # @param database [String]
      # @param table_name [String]
      # @return [Boolean]
      def ambiguous_table?(database, table_name) = ambiguous_tables.key?([database, table_name])

      # Resolve a +has_many+/+has_one+ target model to +[database, table_name]+,
      # returning +[nil, nil]+ when ambiguous, conflicting, or unknown in a
      # multi-database schema.
      #
      # @param target_name [String]
      # @param assoc_to_db [String, nil]
      # @param fallback_tables [Hash{String => String}]
      # @return [Array(String, String), Array(nil, nil)]
      def resolve_model_target(target_name, assoc_to_db: nil, fallback_tables: {})
        resolved = model_targets[target_name]
        return resolve_known_target(resolved, assoc_to_db) if resolved.is_a?(ModelTarget)
        return [nil, nil] if resolved == :ambiguous || multi_database?

        [assoc_to_db || 'primary', fallback_tables[target_name].presence || target_name.tableize.tr('/', '_')]
      end

      private

      def resolve_known_target(resolved, assoc_to_db)
        return [nil, nil] if assoc_to_db && resolved.database && assoc_to_db != resolved.database

        [resolved.database || assoc_to_db, resolved.table_name]
      end
    end

    class << self
      # Build (and cache per pinned generation when supported) the qualified
      # foreign-key projection for +repository+.
      #
      # @param repository [WoodsMap::Repository]
      # @return [Projection]
      def for(repository)
        return build(repository) unless repository.respond_to?(:cached)

        repository.cached(:schema_fk_projection) { build(repository) }
      rescue StandardError
        empty_projection
      end

      # Build the projection directly from +repository+ without caching.
      #
      # @param repository [WoodsMap::Repository]
      # @return [Projection]
      def build(repository)
        from_units(tables: read_units(repository, 'database_table'), models: read_units(repository, 'model'))
      end

      # Build a qualified projection from raw published +database_table+ and +model+ unit hashes.
      #
      # @param tables [Array<Hash>]
      # @param models [Array<Hash>]
      # @return [Projection]
      def from_units(tables:, models: [])
        active_models = Array(models).reject { |m| m.dig('metadata', 'abstract_class') == true }
        multi_db = multi_database_units?(tables, active_models)
        fks, ambiguous_tables = project_tables(Array(tables), multi_db)
        model_targets = project_models(active_models, multi_db)
        Projection.new(incoming_fks: fks, model_targets: model_targets,
                       ambiguous_tables: ambiguous_tables, multi_database: multi_db).freeze
      end

      # Normalize a published database identifier, returning +nil+ when blank.
      #
      # @param value [Object]
      # @return [String, nil]
      def normalize_db(value) = value.to_s.strip.presence

      # Normalize one incoming FK record into +[from_db, from_table, column, to_db, to_table]+.
      # Legacy unqualified {Erd::Relation} objects are accepted only on a single-database
      # primary schema and fail closed otherwise.
      #
      # @param rel [QualifiedFk, Erd::Relation]
      # @param target_db [String]
      # @param multi_database [Boolean]
      # @return [Array<String>] empty when identity is missing or incompatible
      def normalize_fk(rel, target_db:, multi_database:)
        if rel.respond_to?(:from_db) && rel.respond_to?(:to_db)
          from_db = normalize_db(rel.from_db)
          to_db = normalize_db(rel.to_db)
          return [] unless from_db && to_db

          [from_db, rel.from_table.to_s, rel.column.to_s, to_db, rel.to_table.to_s]
        else
          return [] if multi_database || target_db != 'primary'

          ['primary', rel.from.to_s, rel.column.to_s, 'primary', rel.to.to_s]
        end
      end

      # Format a normalized incoming FK, qualifying with database names whenever
      # the schema is multi-database or either side is non-primary.
      #
      # @param from_db [String]
      # @param from_table [String]
      # @param column [String]
      # @param to_db [String]
      # @param to_table [String]
      # @param multi_database [Boolean]
      # @return [String]
      def format_fk(from_db, from_table, column, to_db, to_table, multi_database:) # rubocop:disable Metrics/ParameterLists
        if multi_database || from_db != 'primary' || to_db != 'primary'
          "#{from_db}.#{from_table}.#{column} → #{to_db}.#{to_table}"
        else
          "#{from_table}.#{column} → #{to_table}"
        end
      end

      # Determine whether standalone {SchemaFacts} inputs reference multiple
      # databases or any non-primary database.
      #
      # @param databases [Array<String, nil>]
      # @param incoming_fks [Array<QualifiedFk, Erd::Relation>]
      # @return [Boolean]
      def multi_database_inputs?(databases:, incoming_fks:)
        fk_dbs = incoming_fks.flat_map do |rel|
          rel.respond_to?(:from_db) && rel.respond_to?(:to_db) ? [rel.from_db, rel.to_db] : []
        end
        multi_db_set?(databases + fk_dbs)
      end

      # @return [Projection]
      def empty_projection
        Projection.new(incoming_fks: [].freeze, model_targets: {}.freeze,
                       ambiguous_tables: {}.freeze, multi_database: false).freeze
      end

      private

      def read_units(repository, type)
        reader = repository.respond_to?(:read_unit_uncached) ? :read_unit_uncached : :unit
        Array(repository.units(type: type)).filter_map do |entry|
          id = entry.is_a?(Hash) ? entry['identifier'] : entry.to_s
          repository.public_send(reader, id, type: type) if id.present?
        end
      end

      def multi_database_units?(tables, models)
        values = Array(tables).map { |u| u.dig('metadata', 'database') }
        models.each do |m|
          values << m.dig('metadata', 'database')
          Array(m.dig('metadata', 'associations')).each { |a| values.push(a['from_db'], a['to_db']) }
        end
        multi_db_set?(values)
      end

      def multi_db_set?(values)
        dbs = values.filter_map { |value| normalize_db(value) }.uniq
        dbs.size > 1 || dbs.any? { |db| db != 'primary' }
      end

      def project_tables(tables, multi_db)
        ambiguous = {}
        fks = []
        group_tables(tables, multi_db).each do |key, units|
          units.size > 1 ? ambiguous[key] = true : append_table_fks(fks, key[0], key[1], units.first)
        end
        sorted = fks.uniq { |fk| [fk.from_db, fk.from_table, fk.column, fk.to_db, fk.to_table] }
                    .sort_by { |fk| [fk.from_db, fk.from_table, fk.column, fk.to_db, fk.to_table] }
        [sorted.freeze, ambiguous.freeze]
      end

      def group_tables(tables, multi_db)
        tables.each_with_object(Hash.new { |h, k| h[k] = [] }) do |unit, grouped|
          table_name = table_name_of(unit)
          db = normalize_db(unit.dig('metadata', 'database')) || (multi_db ? nil : 'primary')
          grouped[[db, table_name]] << unit if table_name && db
        end
      end

      def table_name_of(unit)
        meta = unit['metadata'] || {}
        (meta['table_name'].presence || unit['identifier'].to_s.delete_prefix('table:').presence).to_s.strip.presence
      end

      def append_table_fks(list, db, table_name, unit)
        Array(unit.dig('metadata', 'foreign_keys')).each do |fk|
          column = fk['column'].to_s.strip
          to_table = fk['to_table'].to_s.strip
          next if column.empty? || to_table.empty?

          list << QualifiedFk.new(from_db: db, from_table: table_name, column: column,
                                  to_db: db, to_table: to_table, enforced: true).freeze
        end
      end

      def project_models(models, multi_db)
        grouped = models.each_with_object(Hash.new { |h, k| h[k] = [] }) do |model, map|
          id = model['identifier'].to_s.strip
          map[id] << model unless id.empty?
        end
        grouped.each_with_object({}) { |(id, list), targets| store_model_target(targets, id, list, multi_db) }.freeze
      end

      def store_model_target(targets, id, list, multi_db)
        return targets[id] = :ambiguous if list.size > 1

        meta = list.first['metadata'] || {}
        table_name = meta['table_name'].to_s.strip
        return if table_name.empty?

        db = normalize_db(meta['database']) || (multi_db ? nil : 'primary')
        targets[id] = ModelTarget.new(database: db, table_name: table_name).freeze
      end
    end
  end
end
