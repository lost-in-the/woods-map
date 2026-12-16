# frozen_string_literal: true

module WoodsMap
  # The notes beside the code: what the index knows about a line that the
  # file does not say. Associations get their foreign key, callbacks their
  # place in the resolved chain and their side effects, validations their
  # count, includes their concern. Line matching is by the macro the line
  # starts with, the same reading the extractor's own analysers use.
  class Marginalia
    # area names the metadata a note reads (a key of WoodsMap::Since::KEYS), so
    # ?since= can mark notes whose metadata moved.
    Note = Struct.new(:text, :layer, :link, :links, :area, keyword_init: true)

    ASSOCIATION = /\A\s*(belongs_to|has_many|has_one|has_and_belongs_to_many)\s+:(\w+)/
    CALLBACK = /\A\s*((?:before|after|around)_\w+)\s+:(\w+)/
    VALIDATION = /\A\s*validates?(?:_\w+)?\s+:(\w+)/
    INCLUDE = /\A\s*include\s+((?:::)?[A-Z]\w*(?:::\w+)*)/
    DEFINITION = /\A\s*def\s+(self\.)?(\w+)/

    # @param unit [Hash]
    # @param lifecycle [WoodsMap::Lifecycle]
    # @param table [Hash, nil] the unit's database_table unit, when one exists
    # @param repository [WoodsMap::Repository, nil] pinned generation for resolving indexed concerns
    def initialize(unit, lifecycle:, table: nil, repository: nil)
      @unit = unit
      @metadata = unit['metadata'] || {}
      @lifecycle = lifecycle
      @table = table
      @repository = repository
      @validation_count = Array(@metadata['validations']).size
      @seen_validations = 0
    end

    # @param text [String] one source line
    # @return [Note, nil]
    def for_line(text)
      if (match = text.match(ASSOCIATION)) then association_note(match[1], match[2])
      elsif (match = text.match(CALLBACK)) then callback_note(match[1], match[2])
      elsif text.match?(VALIDATION) then validation_note
      elsif (match = text.match(INCLUDE)) then include_note(match[1])
      end
    end

    private

    def association_note(macro, name)
      assoc = Array(@metadata['associations']).find { |a| a['name'].to_s == name }
      return nil unless assoc

      text = association_text(macro, assoc)
      Note.new(text: text, layer: 'model metadata', link: assoc['target'], area: :associations)
    end

    def association_text(macro, assoc)
      table = @metadata['table_name']
      fk = assoc['foreign_key']
      case macro
      when 'belongs_to'
        enforced = foreign_key_enforced?(fk) ? 'FK' : 'no FK'
        "#{table}.#{fk} → #{assoc['target']}, #{enforced}#{dependent(assoc)}"
      when 'has_many', 'has_one'
        if assoc['through']
          "through #{assoc['through']}, join to #{assoc['target']}"
        else
          enforced = incoming_fk_label(assoc, table, fk)
          "#{assoc['target']}.#{fk} → #{table}#{enforced}#{dependent(assoc)}"
        end
      else
        "join table to #{assoc['target']}"
      end
    end

    def dependent(assoc)
      value = assoc.dig('options', 'dependent')
      value ? ", dependent #{value}" : ''
    end

    def foreign_key_enforced?(column)
      Array(@table&.dig('metadata', 'foreign_keys')).any? { |fk| fk['column'].to_s == column.to_s } ||
        Array(@metadata['foreign_keys']).any? { |fk| (fk['column'] || fk['from_column']).to_s == column.to_s }
    end

    def incoming_fk_label(assoc, table, column)
      return '' if column.blank? || table.blank? || !@repository

      far_table = @repository.model_tables[assoc['target'].to_s].presence || assoc['target'].to_s.tableize.tr('/', '_')
      far_unit = @repository.unit("table:#{far_table}", type: 'database_table')
      return '' unless far_unit

      has_fk = Array(far_unit.dig('metadata', 'foreign_keys')).any? do |fk|
        fk['column'].to_s == column.to_s && fk['to_table'].to_s == table.to_s
      end
      has_fk ? ', FK' : ', no FK'
    rescue StandardError
      ''
    end

    def callback_note(type, filter)
      events = Lifecycle::EVENTS.select { |e| Lifecycle::ORDER[e].include?(type) && chain_position(e, filter) }
      return Note.new(text: "#{type} #{filter}", layer: 'resolved chain', area: :callbacks) if events.empty?

      primary = events.first
      position, step = chain_position(primary, filter)
      total = @lifecycle.steps(primary).size
      effects = step.effects.any? ? ", #{step.effects.join(', ')}" : ''
      Note.new(text: "chain #{position} of #{total} on #{events.join(' & ')}#{effects}", layer: 'resolved chain',
               link: step.side_effects&.dig('jobs_enqueued')&.first, area: :callbacks)
    end

    def chain_position(event, filter)
      step = @lifecycle.steps(event).find { |s| s.filter == filter }
      step && [step.n, step]
    end

    def validation_note
      text = @validation_count.positive? ? "validation (#{@validation_count} recorded on model)" : 'validation'
      Note.new(text: text, layer: 'model metadata', area: :validations)
    end

    def include_note(name)
      written = name.delete_prefix('::')
      if (resolved = resolve_inlined_concern(name, written))
        display = resolved == written ? name : resolved
        return Note.new(text: "concern #{display}, inlined below", layer: 'resolved ancestors',
                        link: resolved, area: :concerns)
      end

      if (resolved = resolve_indexed_concern(name, written))
        display = resolved == written ? name : resolved
        return Note.new(text: "concern #{display}", layer: 'resolved ancestors',
                        link: resolved, area: :concerns)
      end

      Note.new(text: "concern #{name}, not in the index", layer: nil, link: written, area: :concerns)
    end

    # Match +name+, the constant as an `include` line writes it, against the
    # unit's inlined concerns, which Woods records by full name.
    #
    # - A rooted name (`::Canopy::MoneyColumns`) is absolute: only that exact
    #   full name matches.
    # - A relative name (`MoneyColumns` inside `module Canopy`) checks enclosing
    #   lexical namespaces first, then a trailing `::Name` match.
    #
    # @param name [String]
    # @param written [String] +name+ without a leading `::`
    # @return [String, nil] the resolved full name, or nil
    def resolve_inlined_concern(name, written)
      entries = Array(@metadata['inlined_concerns'])
      return (entries.include?(written) ? written : nil) if name.start_with?('::')

      lexical_match = lexical_candidates(written).find { |candidate| entries.include?(candidate) }
      return lexical_match if lexical_match

      suffix = entries.select { |entry| entry.end_with?("::#{written}") }
      suffix.one? ? suffix.first : nil
    end

    # Resolve a non-inlined `include` target against lexical enclosing namespaces
    # in the unit's recorded dependencies and the pinned generation's index.
    #
    # @param name [String]
    # @param written [String] +name+ without a leading `::`
    # @return [String, nil] the resolved indexed identifier, or nil
    def resolve_indexed_concern(name, written)
      candidates = name.start_with?('::') ? [written] : lexical_candidates(written)
      from_dependency(candidates, name, written) || from_repository(candidates)
    end

    def lexical_candidates(written)
      parts = @unit['identifier'].to_s.split('::')
      parts.pop
      candidates = []
      while parts.any?
        candidates << "#{parts.join('::')}::#{written}"
        parts.pop
      end
      candidates << written
    end

    def from_dependency(candidates, name, written)
      deps = Array(@unit['dependencies']).select do |dep|
        dep.is_a?(Hash) && %w[include extend prepend].include?(dep['via'].to_s)
      end
      targets = deps.filter_map { |d| d['target'].to_s.presence }.uniq
      match = candidates.find { |candidate| targets.include?(candidate) }
      return match if match
      return nil if name.start_with?('::')

      suffix = targets.select { |target| target.end_with?("::#{written}") }
      suffix.one? ? suffix.first : nil
    end

    def from_repository(candidates)
      return nil unless @repository

      candidates.find do |candidate|
        (@repository.respond_to?(:identifier_types) && Array(@repository.identifier_types(candidate)).any?) ||
          (@repository.respond_to?(:graph_node) && @repository.graph_node(candidate))
      end
    end
  end
end
