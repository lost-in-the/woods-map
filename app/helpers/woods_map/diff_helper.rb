# frozen_string_literal: true

module WoodsMap
  # Helpers for syntax-highlighted, reference-linked unified diff rendering.
  module DiffHelper
    # Project published reference spans of a current-generation unit onto composite lines for diffs.
    #
    # @param unit [Hash, nil]
    # @return [Hash{Integer => Array<WoodsMap::References::Link>}]
    def diff_references(unit)
      return {} unless unit && current_repository

      rows = WoodsMap::CompositeSource.new(unit).file_lines
      WoodsMap::References.new(current_repository, unit).by_source_line(rows)
    rescue StandardError
      {}
    end

    # Link a diff line's `after` number to its file line on the current unit's Code tab.
    #
    # @param line_number [Integer, nil]
    # @param unit [Hash, nil]
    # @param since [String, nil]
    # @return [ActiveSupport::SafeBuffer, String, nil]
    def diff_after_line_link(line_number, unit:, since: nil)
      return line_number unless line_number && unit

      file_line = WoodsMap::References.file_line(unit, line_number.to_i)
      return line_number unless file_line

      link_to(line_number.to_s,
              woods_map.unit_path(type: unit['type'], identifier: unit['identifier'],
                                  **{ since: since }.compact, anchor: "L#{file_line}"),
              class: 'ln-link')
    end

    # Syntax-highlight one unified diff line and project published reference links when available.
    #
    # @param line [Hash]
    # @param language [String]
    # @param refs [Hash{Integer => Array<WoodsMap::References::Link>}]
    # @param unit_path [#call]
    # @return [ActiveSupport::SafeBuffer]
    def diff_line_html(line, language:, refs:, unit_path:)
      text = line['text'].to_s
      line_refs = line['op'] != '-' && line['after'] ? { 1 => refs.fetch(line['after'].to_i, []) } : {}
      html = WoodsMap::Highlighter.lines(text, language: language, references: line_refs,
                                               unit_path: unit_path).first.to_s
      html.html_safe # rubocop:disable Rails/OutputSafety -- Highlighter escapes every input and emits only its own tags
    end

    # The diff of one changed record on the range Changed tab: Woods' unified
    # diff (woods#802) for a focused row, a focus link otherwise, so a page
    # of many changes does not open every payload twice.
    #
    # @param change [Hash] a `changed` record
    # @param report [WoodsMap::RangeReport]
    # @param range_url [#call] the page's URL with overrides
    # @return [ActiveSupport::SafeBuffer, String]
    def changed_diff(change, report, range_url)
      return tag.span('no source on both sides', class: 'mut') unless report.diffable?(change)
      unless report.focused?(change)
        return link_to('show the diff', range_url.call(focus: change['identifier'], focus_type: change['type'],
                                                       lens: 'changed', anchor: 'chg'))
      end

      diff = SourceDiff.new(woods_map_config.index_path, identifier: change['identifier'], type: change['type'],
                                                         from: report.from_generation, to: report.to_generation)
      return tag.span(diff.message, class: 'mut') unless diff.state == :available

      since = report.from_generation ? "gen:#{report.from_generation}" : nil
      source_diff_block(change['identifier'], diff, unit: diff_unit_for(change, report), since: since)
    end

    private

    def diff_unit_for(change, report)
      return nil unless report.current?(change, generation: report.generation_of_change(change))

      current_repository&.unit(change['identifier'], type: change['type'])
    end

    def source_diff_block(name, diff, unit: nil, since: nil)
      counts = diff.changes
      eyebrow = "diff, #{name}, #{line_delta(counts['added_lines'], counts['removed_lines'])}"
      render('woods_map/components/diff', name: name, hunks: diff.hunks, coverage: counts['coverage'],
                                          eyebrow: eyebrow, unit: unit, since: since)
    end
  end
end
