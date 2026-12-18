# frozen_string_literal: true

module WoodsMap
  # Navigation uses published typed identities, never an inferred table identifier.
  # Same-name tables need database metadata on both sides in a multi-database index.
  class SchemaNavigation
    # @param repository [Repository]
    def initialize(repository)
      @repository = repository
    end

    # @param unit [Hash]
    # @return [Hash, nil] the unique published table behind a concrete model
    def table_for(unit)
      return unless unit['type'] == 'model' && unit.dig('metadata', 'abstract_class') != true

      name = unit.dig('metadata', 'table_name').presence
      return unless name

      matches = records('database_table').select { |table| table_name(table) == name && same_database?(unit, table) }
      matches.one? ? matches.first : nil
    end

    # @param unit [Hash]
    # @return [String, nil] why no direct counterpart can be offered
    def table_limit(unit)
      return if table_for(unit) || unit['type'] != 'model' || unit.dig('metadata', 'abstract_class') == true
      return if unit.dig('metadata', 'table_name').blank?

      if records('database_table').any? { |table| table_name(table) == unit.dig('metadata', 'table_name') }
        'Table Schema unavailable: database or table identity is ambiguous.'
      else
        'Table Schema unavailable: table not indexed.'
      end
    end

    # @param type [String]
    # @param identifier [String]
    # @return [Hash, nil] only an exact, unique, published typed identity
    def find(type, identifier)
      return unless %w[model database_table].include?(type)

      matches = records(type).select { |unit| unit['identifier'] == identifier }
      matches.first if matches.one?
    end

    # @param unit [Hash] the model or table that owns the association list
    # @param name [String]
    # @return [Hash, nil] the association's exact published model target
    def related_for(unit, name)
      model = unit['type'] == 'database_table' ? owning_model_for(unit) : unit
      assoc = association_for(model, name)
      return unless assoc

      target = find('model', assoc['target'])
      return unless target && association_databases_match?(assoc, model, target)

      target
    end

    # @param origin [Hash]
    # @param association [String, nil]
    # @return [Hash, nil] destination that the proposed origin actually links to
    def origin_target(origin, association)
      association ? related_for(origin, association) : table_for(origin)
    end

    def owning_model_for(table)
      names = [table.dig('metadata', 'model'), *Array(table.dig('metadata', 'models'))].compact.uniq
      models = names.filter_map { |name| find('model', name) }
      models.select! { |model| table_for(model)&.fetch('identifier') == table['identifier'] }
      models.first if models.one?
    end

    private

    def association_for(model, name)
      matches = Array(model&.dig('metadata', 'associations')).select { |assoc| assoc['name'] == name }
      return unless matches.one?

      assoc = matches.first
      assoc unless assoc['type'] == 'belongs_to' && assoc['polymorphic'].present?
    end

    def association_databases_match?(assoc, model, target)
      (assoc['to_db'].blank? || assoc['to_db'] == target.dig('metadata', 'database')) &&
        (assoc['from_db'].blank? || assoc['from_db'] == model.dig('metadata', 'database'))
    end

    def records(type)
      @records ||= {}
      @records[type] ||= Array(@repository.units(type: type)).filter_map do |entry|
        id = entry['identifier']
        record = @repository.unit(id, type: type) if id.present?
        record if record && record.values_at('identifier', 'type') == [id, type]
      end
    end

    def table_name(unit)
      unit.dig('metadata', 'table_name').presence || unit['identifier'].to_s.delete_prefix('table:')
    end

    def same_database?(model, table)
      multi = qualified_databases?
      model_db = model.dig('metadata', 'database').presence || (multi ? nil : 'primary')
      table_db = table.dig('metadata', 'database').presence || (multi ? nil : 'primary')
      model_db && table_db && model_db == table_db
    end

    def qualified_databases?
      return @qualified_databases if defined?(@qualified_databases)

      @qualified_databases = (records('model') + records('database_table')).any? do |unit|
        values = [unit.dig('metadata', 'database')]
        Array(unit.dig('metadata', 'associations')).each { |a| values.push(a['from_db'], a['to_db']) }
        values.any? { |value| value.present? && value != 'primary' }
      end
    end
  end
end
