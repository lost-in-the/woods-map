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
    # @param all_incoming_fks [Array<Erd::Relation>] enforced DB FKs pointing at this table
    # @param tables [Hash{String => String}] model identifier => table name
    def initialize(table_name:, assoc_metadata:, foreign_keys:, analysis:, unmodelled_table:, database:, # rubocop:disable Metrics/ParameterLists
                   all_incoming_fks: [], tables: {})
      @table_name = table_name
      @associations = Array(assoc_metadata['associations'])
      @foreign_keys = foreign_keys
      @analysis = analysis
      @unmodelled_table = unmodelled_table
      @database = database || 'primary'
      @all_incoming_fks = Array(all_incoming_fks)
      @tables = tables
    end

    # @param repository [WoodsMap::Repository]
    # @return [Array<Erd::Relation>] enforced DB foreign keys across the schema
    def self.incoming_fks_for(repository)
      Erd.for(repository).relations.select(&:enforced)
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
        ['incoming FK without association', na || join_or_none(unmapped_incoming_fks), 'database foreign keys'],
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

    def unmapped_incoming_fks
      return [] if @unmodelled_table || @table_name.blank?

      mapped = mapped_incoming_pairs
      @all_incoming_fks.select { |r| r.enforced && r.to == @table_name && mapped.exclude?([r.from, r.column]) }
                       .map { |r| "#{r.from}.#{r.column} → #{r.to}" }
    end

    def mapped_incoming_pairs
      @associations.each_with_object(Set.new) do |assoc, set|
        next unless %w[has_many has_one].include?(assoc['type'].to_s) && !assoc['through']

        far = @tables[assoc['target'].to_s].presence || assoc['target'].to_s.tableize.tr('/', '_')
        set << [far, assoc['foreign_key'].to_s]
      end
    end

    def cross_database
      @associations.select { |a| a['from_db'] && a['to_db'] && a['from_db'] != a['to_db'] }
                   .map { |a| "#{a['name']}: #{a['from_db']} → #{a['to_db']}" }
    end

    def fk_on?(column) = @foreign_keys.any? { |fkey| fkey['column'].to_s == column.to_s }
    def join_or_none(list, empty = 'none') = list.any? ? list.join(', ') : empty
  end
end
