# frozen_string_literal: true

module WoodsMap
  # Projects a published concern unit's reference spans onto its de-commented
  # lines in a host unit's effective-class view, compensating for leading spaces
  # removed when the concern block was de-commented.
  module ConcernReferences
    module_function

    # @param repository [WoodsMap::Repository, nil]
    # @param name [String] concern identifier
    # @param lines [Array<WoodsMap::CompositeSource::Line>]
    # @return [Hash{Integer => Array<WoodsMap::References::Link>}]
    def for_lines(repository, name, lines)
      return {} unless repository && lines.any?

      concern = repository.unit(name, type: 'concern')
      return {} unless concern.is_a?(Hash)

      concern_lines = CompositeSource.new(concern).file_lines
      return {} if concern_lines.empty?

      projected = References.new(repository, concern).by_source_line(concern_lines)
      return {} if projected.empty?

      map_links(concern_lines, lines, projected)
    rescue IOError
      {}
    end

    def map_links(concern_lines, inlined_lines, projected)
      mapped = {}
      concern_lines.zip(inlined_lines).each do |source_line, target_line|
        break unless target_line

        links = Array(projected[source_line.number]).reject(&:popover)
        next if links.blank?

        shift = leading_space_shift(source_line.text, target_line.text)
        next unless shift

        adjusted = shift.zero? ? links : shift_links(links, shift)
        mapped[target_line.number] = adjusted if adjusted.any?
      end
      mapped
    end

    def leading_space_shift(source_text, target_text)
      return 0 if source_text.b == target_text.b
      return nil unless source_text.bytesize > target_text.bytesize && source_text.b.end_with?(target_text.b)

      prefix = source_text.byteslice(0, source_text.bytesize - target_text.bytesize)
      prefix.match?(/\A +\z/) ? prefix.bytesize : nil
    end

    def shift_links(links, shift)
      links.filter_map do |link|
        next if link.column < shift

        adjusted = link.dup
        adjusted.column = link.column - shift
        adjusted
      end
    end
  end
end
