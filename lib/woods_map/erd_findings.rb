# frozen_string_literal: true

module WoodsMap
  # Schema findings over the whole database (B6-ERD), each the set
  # difference of published facts: the tables' foreign keys, the models'
  # associations and their databases. Nothing here ran against a database.
  class ErdFindings
    include Enumerable

    Finding = Struct.new(:severity, :rule, :where, :evidence, keyword_init: true)

    # @param erd [Erd]
    def initialize(erd)
      @erd = erd
      @list = unenforced + orphan_keys + unindexed_foreign_keys + cross_database_findings + unmodelled +
              unresolved + polymorphic_findings
    end

    # @yieldparam finding [Finding]
    def each(&block)
      @list.each(&block)
    end

    # @return [Integer]
    delegate :size, to: :@list

    # @param table [Erd::Table]
    # @return [Array<Finding>] the findings that name this table, with severity intact
    def for_table_findings(table)
      select { |f| f.where.any? { |w| w == table.name || w.start_with?("#{table.name}.") } }
    end

    # @param table [Erd::Table]
    # @return [Array<String>] the rules of the findings that name this table
    def for_table(table)
      for_table_findings(table).map(&:rule)
    end

    # @return [Hash{Symbol => Integer}] the facts tiles' numbers
    def counts
      fks = @erd.relations.select(&:enforced)
      { tables: @erd.tables.size, modelled: @erd.tables.count(&:model), unmodelled: @erd.unmodelled.size,
        foreign_keys: fks.size, fks_with_association: fks.count(&:association),
        associations_without_fk: @erd.relations.count { |r| !r.enforced } + polymorphic.size,
        polymorphic: polymorphic.size, cross_database: cross_database.size }
    end

    # @return [Array<String>] "analytics ↔ primary" pairs crossed by an association
    def cross_database_pairs
      cross_database.map { |_, a| [a['from_db'], a['to_db']].sort.join(' ↔ ') }.uniq
    end

    private

    def polymorphic
      @erd.associations.select { |_, a| a['type'].to_s == 'belongs_to' && a['polymorphic'] }
    end

    def cross_database
      @erd.associations.select { |_, a| @erd.cross_db?(a) }
    end

    def unenforced
      @erd.relations.reject(&:enforced).map do |r|
        model, assoc = @erd.belongs_to.find do |m, a|
          m.dig('metadata', 'table_name') == r.from && a['foreign_key'].to_s == r.column
        end
        Finding.new(severity: :blocking, rule: 'association without a foreign key, not polymorphic',
                    where: ["#{model&.dig('identifier')} belongs_to :#{assoc&.dig('name')}", "#{r.from}.#{r.column}"],
                    evidence: 'association with no foreign key')
      end
    end

    def orphan_keys
      @erd.relations.select { |r| r.enforced && !r.association && @erd.table_named(r.from)&.model }.map do |r|
        Finding.new(severity: :blocking, rule: 'foreign key without an association',
                    where: ["#{r.from}.#{r.column} → #{r.to}", "no belongs_to on #{@erd.table_named(r.from).model}"],
                    evidence: 'foreign key with no association')
      end
    end

    def unindexed_foreign_keys
      @erd.tables.flat_map { |table| unindexed_table_columns(table) }
    end

    def unindexed_table_columns(table)
      indexed = indexed_leading_columns(table)
      seen = Set.new
      fk_findings = table.foreign_keys.filter_map { |fk| unindexed_fk_finding(table, fk, indexed, seen) }
      fk_findings + unindexed_belongs_to_findings(table, indexed, seen)
    end

    def unindexed_fk_finding(table, fkey, indexed, seen)
      col = (fkey['column'] || fkey['from_column']).to_s
      return if col.empty? || col == table.primary_key.to_s || indexed.include?(col) || !seen.add?(col)

      Finding.new(severity: :warn, rule: 'foreign key column has no index',
                  where: ["#{table.name}.#{col} → #{fkey['to_table']}", "no index starting with #{col}"],
                  evidence: 'foreign key without leading index')
    end

    def unindexed_belongs_to_findings(table, indexed, seen)
      @erd.belongs_to.filter_map do |model, assoc|
        next unless model.dig('metadata', 'table_name') == table.name

        col = assoc['foreign_key'].to_s
        next if col.empty? || col == table.primary_key.to_s || indexed.include?(col) || !seen.add?(col)

        Finding.new(severity: :warn, rule: 'belongs_to column has no index',
                    where: ["#{table.name}.#{col}", "no index starting with #{col} (#{model['identifier']})"],
                    evidence: 'belongs_to foreign key without leading index')
      end
    end

    def indexed_leading_columns(table)
      table.indexes.filter_map do |idx|
        cols = idx.is_a?(Hash) ? Array(idx['columns'] || idx[:columns]) : []
        cols.first&.to_s
      end
    end

    def cross_database_findings
      cross_database.map do |model, a|
        Finding.new(severity: :note, rule: 'cross-database association, no FK, no join',
                    where: ["#{model['identifier']} #{a['type']} :#{a['name']}", "#{a['from_db']} → #{a['to_db']}"],
                    evidence: 'models on two databases')
      end
    end

    def unmodelled
      @erd.unmodelled.map do |name|
        Finding.new(severity: :note, rule: 'unmodelled table', where: [name], evidence: 'table with no model')
      end
    end

    def unresolved
      @erd.unresolved_unmodelled.map do |name|
        Finding.new(severity: :note, rule: 'analysis names a table the index does not publish', where: [name],
                    evidence: 'named by the graph analysis')
      end
    end

    def polymorphic_findings
      tables = polymorphic.filter_map { |model, _| model.dig('metadata', 'table_name') }.uniq
      return [] if tables.empty?

      [Finding.new(severity: :note, rule: 'polymorphic columns without FK, by design', where: tables,
                   evidence: 'polymorphic associations')]
    end
  end
end
