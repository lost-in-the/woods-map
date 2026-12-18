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
    Note = Struct.new(:text, :layer, :link, :link_type, :links, :area, keyword_init: true)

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
          "#{assoc['target']}.#{fk} → #{table}#{dependent(assoc)}"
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
      @seen_validations += 1
      Note.new(text: "validation #{@seen_validations} of #{@validation_count}", layer: 'model metadata',
               area: :validations)
    end

    def include_note(name)
      written = name.delete_prefix('::')
      if (resolved = resolve_inlined_concern(name, written))
        text = "concern #{resolved == written ? name : resolved}, inlined below"
        return concern_note(text, resolved, 'resolved ancestors')
      end
      if (resolved = resolve_indexed_concern(name, written))
        return concern_note("concern #{resolved == written ? name : resolved}", resolved, 'resolved ancestors')
      end

      concern_note("concern #{name}, not in the index", written, nil)
    end

    def concern_note(text, link, layer)
      Note.new(text: text, layer: layer, link: link, link_type: 'concern', area: :concerns)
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
      from_dependency(candidates, name, written) || candidates.find { |candidate| indexed_concern?(candidate) }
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
      targets = concern_dependency_targets
      match = candidates.find { |candidate| targets.include?(candidate) }
      return match if match
      return nil if name.start_with?('::')

      suffix = targets.select { |target| target.end_with?("::#{written}") }
      suffix.one? ? suffix.first : nil
    end

    def concern_dependency_targets
      Array(@unit['dependencies']).filter_map do |dep|
        next unless concern_include_dep?(dep)

        target = dep['target'].to_s.presence
        target if target && (!@repository || indexed_concern?(target))
      end.uniq
    end

    def concern_include_dep?(dep)
      dep.is_a?(Hash) && dep['type'].to_s == 'concern' && %w[include extend prepend].include?(dep['via'].to_s)
    end

    def indexed_concern?(candidate)
      return false unless @repository

      concern_in_types?(candidate) ||
        (@repository.respond_to?(:graph_node) && !@repository.graph_node(candidate, type: 'concern').nil?) ||
        (@repository.respond_to?(:unit) && !@repository.unit(candidate, type: 'concern').nil?)
    rescue IOError
      false
    end

    def concern_in_types?(candidate)
      @repository.respond_to?(:identifier_types) && Array(@repository.identifier_types(candidate)).include?('concern')
    end
  end
end
