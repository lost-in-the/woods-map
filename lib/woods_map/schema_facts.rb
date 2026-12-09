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
    def initialize(table_name:, assoc_metadata:, foreign_keys:, analysis:, unmodelled_table:, database:) # rubocop:disable Metrics/ParameterLists
      @table_name = table_name
      @associations = Array(assoc_metadata['associations'])
      @foreign_keys = foreign_keys
      @analysis = analysis
      @unmodelled_table = unmodelled_table
      @database = database || 'primary'
    end

    # @return [Array<Array(String, String, String)>] fact, value, source
    def rows
      na = @unmodelled_table ? 'not applicable (unmodelled table)' : nil
      [
        ['association without FK', na || join_or_none(unenforced), 'associations ∖ foreign_keys'],
        ['FK without association', na || join_or_none(orphan_keys), 'foreign_keys ∖ associations'],
        ['cross-database', join_or_none(cross_database, "none, all on #{@database}"), 'from_db / to_db'],
        ['unmodelled tables', join_or_none(unmodelled), 'graph_analysis.unmodelled_tables']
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

    def cross_database
      @associations.select { |a| a['from_db'] && a['to_db'] && a['from_db'] != a['to_db'] }
                   .map { |a| "#{a['name']}: #{a['from_db']} → #{a['to_db']}" }
    end

    def unmodelled
      Array(@analysis['unmodelled_tables']).map { |t| t.is_a?(Hash) ? t['table'] || t['name'] : t.to_s }
    end

    def fk_on?(column) = @foreign_keys.any? { |fkey| fkey['column'].to_s == column.to_s }
    def join_or_none(list, empty = 'none') = list.any? ? list.join(', ') : empty
  end
end
