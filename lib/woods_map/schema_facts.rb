# frozen_string_literal: true

module WoodsMap
  # The Database facts table on a unit's Schema tab: unenforced belongs_to
  # associations, orphan foreign keys, cross-database links and unmodelled
  # tables, scoped cleanly for both model and database_table units.
  class SchemaFacts
    # @param table_name [String, nil]
    # @param assoc_metadata [Hash] owning model metadata (empty for an unmodelled table)
    # @param foreign_keys [Array<Hash>]
    # @param analysis [Hash]
    # @param unmodelled_table [Boolean] true for a database_table with no owning model
    # @param database [String, nil]
    # @param all_incoming_fks [Array<SchemaFkIdentity::QualifiedFk, Erd::Relation>] enforced DB FKs
    # @param tables [Hash{String => String}] model identifier => table name
    # @param fk_projection [SchemaFkIdentity::Projection, nil] qualified repository projection
    def initialize(table_name:, assoc_metadata:, foreign_keys:, analysis:, unmodelled_table:, database:, # rubocop:disable Metrics/ParameterLists
                   all_incoming_fks: [], tables: {}, fk_projection: nil)
      @table_name = table_name
      @assoc_metadata = assoc_metadata || {}
      @associations = Array(@assoc_metadata['associations'])
      @foreign_keys = foreign_keys
      @analysis = analysis
      @unmodelled_table = unmodelled_table
      @raw_database = SchemaFkIdentity.normalize_db(database)
      @database = @raw_database || 'primary'
      @all_incoming_fks = Array(all_incoming_fks)
      @tables = tables
      @fk_projection = fk_projection
    end

    # @param repository [WoodsMap::Repository]
    # @return [Array<SchemaFkIdentity::QualifiedFk>] enforced DB foreign keys across the schema
    def self.incoming_fks_for(repository)
      SchemaFkIdentity.for(repository).incoming_fks
    rescue StandardError
      []
    end

    # @param repository [WoodsMap::Repository]
    # @param unit [Hash]
    # @return [Hash, nil] owning model unit for a database_table unit
    def self.owning_model_for(repository, unit)
      return nil unless unit['type'] == 'database_table'

      meta = unit['metadata'] || {}
      name = meta['model'].presence || Array(meta['models']).first
      name && repository.unit(name, type: 'model')
    end

    # Format one published index relative to +column+: composite column order,
    # non-leading flag, uniqueness, and partial +where+ predicate.
    #
    # @param idx [Hash]
    # @param column [String]
    # @return [String]
    def self.format_index(idx, column)
      cols = Array(idx['columns']).map(&:to_s)
      parts = [idx['name']]
      if cols.size > 1
        parts << "(#{cols.join(', ')})"
        parts << 'non-leading' unless cols.first == column.to_s
      end
      parts << 'unique' if idx['unique']
      parts << "where #{idx['where']}" if idx['where'].present?
      parts.join(', ')
    end

    # @return [Array<Array(String, String, String)>] fact, value, source
    def rows
      na = @unmodelled_table ? 'not applicable (unmodelled table)' : nil
      [
        ['association without FK', na || join_or_none(unenforced), 'associations ∖ foreign_keys'],
        ['FK without association', na || join_or_none(orphan_keys), 'foreign_keys ∖ associations'],
        ['incoming FK without association', na || incoming_fk_fact, 'database foreign keys'],
        ['cross-database', join_or_none(cross_database, "none, all on #{@database}"), 'from_db / to_db']
      ]
    end

    private

    def unenforced
      @associations.filter_map do |a|
        next unless a['type'].to_s == 'belongs_to' && !a['through']
        next if !a['polymorphic'] && a['foreign_key'].present? && fk_on?(a['foreign_key'])

        "#{@table_name}.#{a['foreign_key']}#{' (polymorphic)' if a['polymorphic']}"
      end
    end

    def orphan_keys
      return [] if @unmodelled_table

      linked = @associations.map { |a| a['foreign_key'].to_s }
      @foreign_keys.reject { |fkey| linked.include?(fkey['column'].to_s) }
                   .map { |fkey| "#{fkey['column']} → #{fkey['to_table']}" }
    end

    def incoming_fk_fact
      return 'none' if @table_name.blank?

      target_db, error = resolve_target_database
      return error if error
      return 'unknown (ambiguous table identity)' if @fk_projection&.ambiguous_table?(target_db, @table_name)

      join_or_none(unmapped_incoming_fks(target_db))
    end

    def resolve_target_database
      assoc_db = SchemaFkIdentity.normalize_db(@assoc_metadata['database'])
      return [nil, 'unknown (conflicting database identity)'] if conflicting_database?(assoc_db)

      db = @raw_database || (multi_database? ? nil : 'primary')
      db ? [db, nil] : [nil, 'unknown (database identity unavailable)']
    end

    def conflicting_database?(assoc_db) = @raw_database && assoc_db && @raw_database != assoc_db

    def unmapped_incoming_fks(target_db)
      mapped = mapped_incoming_pairs(target_db)
      matched = @all_incoming_fks.filter_map { |rel| matching_incoming_fk(rel, target_db, mapped) }
      matched.uniq.sort.map { |fk| SchemaFkIdentity.format_fk(*fk, multi_database: multi_database?) }
    end

    def matching_incoming_fk(rel, target_db, mapped)
      return unless rel.enforced

      from_db, from_table, column, to_db, to_table =
        SchemaFkIdentity.normalize_fk(rel, target_db: target_db, multi_database: multi_database?)
      return unless to_db == target_db && to_table == @table_name
      return if mapped.include?([from_db, from_table, column])

      [from_db, from_table, column, to_db, to_table]
    end

    def mapped_incoming_pairs(target_db)
      @associations.each_with_object(Set.new) do |assoc, set|
        pair = mapped_incoming_pair(assoc, target_db)
        set << pair if pair
      end
    end

    def mapped_incoming_pair(assoc, target_db)
      return unless %w[has_many has_one].include?(assoc['type'].to_s) && !assoc['through'] && !assoc['polymorphic']

      column = assoc['foreign_key'].to_s.strip
      return if column.empty?

      assoc_from_db = SchemaFkIdentity.normalize_db(assoc['from_db'])
      return if assoc_from_db && assoc_from_db != target_db

      far_db, far_table = resolve_association_target(assoc, target_db)
      [far_db, far_table, column] if far_db && far_table.present?
    end

    def resolve_association_target(assoc, target_db)
      target_name = assoc['target'].to_s.strip
      return [nil, nil] if target_name.empty?

      assoc_to_db = SchemaFkIdentity.normalize_db(assoc['to_db'])
      if @fk_projection
        return @fk_projection.resolve_model_target(target_name, assoc_to_db: assoc_to_db, fallback_tables: @tables)
      end

      far_table = @tables[target_name].presence || target_name.tableize.tr('/', '_')
      [assoc_to_db || (multi_database? ? nil : target_db), far_table]
    end

    def multi_database?
      return @fk_projection.multi_database? if @fk_projection

      @multi_database ||= SchemaFkIdentity.multi_database_inputs?(
        databases: [@raw_database, @assoc_metadata['database']],
        incoming_fks: @all_incoming_fks
      )
    end

    def cross_database
      @associations.select { |a| a['from_db'] && a['to_db'] && a['from_db'] != a['to_db'] }
                   .map { |a| "#{a['name']}: #{a['from_db']} → #{a['to_db']}" }
    end

    def fk_on?(column) = @foreign_keys.any? { |fkey| fkey['column'].to_s == column.to_s }
    def join_or_none(list, empty = 'none') = list.any? ? list.join(', ') : empty
  end
end
