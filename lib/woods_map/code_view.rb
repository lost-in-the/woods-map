# frozen_string_literal: true

require 'erb'

module WoodsMap
  # The Code tab: the composite source as lines with their numbers, syntax
  # classes, marginalia and reference links, in one of the two lenses (D-6).
  #
  # - *as written*: the file's own lines with the file's numbers;
  # - *effective class*: the schema header folded above the class, the file's
  #   lines, and each inlined concern de-commented under an "included from"
  #   fold with `c:N` numbers.
  class CodeView
    Row = Struct.new(:kind, :number, :label, :html, :note, :fold, :concern, :composite, keyword_init: true)

    LENSES = %w[written effective].freeze

    # @param unit [Hash]
    # @param lens [String] one of {LENSES}
    # @param references [WoodsMap::References]
    # @param marginalia [WoodsMap::Marginalia]
    # @param unit_path [#call] identifier, type => URL
    # @param callers [Hash{String, nil => Array<Callers::Call>}] calls into this unit by method (B-13)
    # @param repository [WoodsMap::Repository, nil] pinned generation for linking fold headers
    def initialize(unit, lens:, references:, marginalia:, unit_path:, callers: {}, repository: nil) # rubocop:disable Metrics/ParameterLists
      @unit = unit
      @callers = callers
      @repository = repository
      @definitions = definition_lines
      @lens = LENSES.include?(lens.to_s) ? lens.to_s : 'effective'
      @composite = CompositeSource.new(unit)
      @references = references
      @marginalia = marginalia
      @unit_path = unit_path
    end

    attr_reader :lens, :composite

    # @return [Array<Row>] what the view renders, in order
    def rows
      @rows ||= @lens == 'written' ? written_rows : effective_rows
    end

    # @return [Boolean] whether any row carries a note, so the notes lane has something to show
    def annotated?
      rows.any?(&:note)
    end

    # @return [Array<Array(String, String)>] identifier and type of every linked unit, in first-link order
    def linked_targets
      rows
      @linked_targets || []
    end

    # @return [Array<References::Ambiguity>] ambiguous references the rows link, for their popovers
    def ambiguities
      rows
      @references.ambiguities
    end

    # @return [Integer] lines in the file itself
    def line_count
      @composite.file_lines.size
    end

    # @return [Integer, nil] the file line of the first class or module definition
    delegate :definition_line, to: :@composite

    private

    def written_rows
      links = @references.by_source_line(@composite.file_lines)
      @linked_targets = links.sort.flat_map do |_, list|
        list.filter_map do |link|
          [link.identifier, link.type] if link.identifier
        end
      end.uniq
      highlighted = highlight(@composite.file_lines, links)
      @composite.file_lines.zip(highlighted).map do |line, html|
        file_line = line.label.to_i
        Row.new(kind: :line, number: file_line, label: line.label, html: html, composite: line.number,
                note: @marginalia.for_line(line.text) || caller_note(file_line))
      end
    end

    def effective_rows
      rows = []
      header = @composite.header.reject(&:empty?)
      rows << Row.new(kind: :fold, html: header_summary(header), fold: :header) if header.any?
      rows.concat(written_rows)
      @composite.concerns.each do |name, lines|
        rows << Row.new(kind: :fold, html: "included from #{fold_unit_link(name, 'concern')}, #{lines.size} lines",
                        fold: :concern, concern: name)
        rows.concat(concern_rows(name, lines))
      end
      rows
    end

    def concern_rows(name, lines)
      links = ConcernReferences.for_lines(@repository, name, lines)
      highlight(lines, links).zip(lines).map do |html, line|
        Row.new(kind: :line, label: line.label, html: html, composite: line.number,
                note: @marginalia.for_line(line.text), concern: name)
      end
    end

    # file line => method name, for the unit's own definite definitions (W-2)
    def definition_lines
      Array(@unit.dig('metadata', 'methods')).each_with_object({}) do |entry, lines|
        next unless entry.is_a?(Hash) && !entry['candidate'] &&
                    entry['owner'] == @unit['identifier'] && entry['line'].is_a?(Integer)

        line = References.file_line(@unit, entry['line'])
        lines[line] ||= entry['name'] if line
      end
    end

    # The margin's "called from" on a definition line (B-13).
    def caller_note(file_line)
      calls = @callers[@definitions[file_line]] if @definitions.key?(file_line)
      return unless calls&.any?

      first_calls = calls.uniq(&:caller)
      shown = first_calls.first(2)
      links = shown.filter_map do |call|
        next unless @unit_path

        href = @unit_path.call(call.caller, call.caller_type)
        href = "#{href}#L#{call.line}" if call.line
        [call.caller, href]
      end
      more = first_calls.size > 2 ? " +#{first_calls.size - 2}" : ''
      Marginalia::Note.new(text: "called from #{calls.size}: #{shown.map(&:caller).join(', ')}#{more}",
                           layer: 'reference spans', links: links)
    end

    def header_summary(header)
      table = header.find { |line| line.start_with?('Table:') }.to_s.sub('Table:', '').strip
      columns = header.grep(/\A\s{2}\w+\s{2,}/).map { |line| line.strip.split(/\s+/).first(2).join(':') }
      shown = columns.first(6)
      rest = columns.size - shown.size
      more = rest.positive? ? ", #{rest} more" : ''
      summary = ERB::Util.html_escape("# schema: #{table}, #{shown.join(', ')}#{more}")
      table_link = table.empty? ? nil : fold_unit_link("table:#{table}", 'database_table', label: 'open table')
      table_link&.include?('<a ') ? "#{summary} · #{table_link}" : summary
    end

    def fold_unit_link(identifier, type, label: identifier)
      escaped = ERB::Util.html_escape(label)
      return escaped unless @repository && @unit_path
      return escaped unless @repository.graph_node(identifier, type: type) || @repository.unit(identifier, type: type)

      href = ERB::Util.html_escape(@unit_path.call(identifier, type))
      "<a href=\"#{href}\">#{escaped}</a>"
    end

    def highlight(lines, links = {})
      references = lines.each_with_index.to_h { |line, index| [index + 1, links.fetch(line.number, [])] }
      source = "#{lines.map(&:text).join("\n")}\n"
      Highlighter.lines(source, language: Highlighter.language_for(@unit['file_path']),
                                references: references, unit_path: @unit_path)
    end
  end
end
