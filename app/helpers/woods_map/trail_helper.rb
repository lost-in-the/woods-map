# frozen_string_literal: true

module WoodsMap
  # Helpers for the Trail (notes/trail.md): step titles and links, pin
  # toggles and the board's own URLs, all from the board's query.
  module TrailHelper
    # @param query [Hash] a board query ({TrailBoard#to_query})
    # @return [String]
    def trail_board_path(query)
      woods_map.trail_path(query)
    end

    # @param step [LifecycleBuilder::Step]
    # @return [String] `Unit#method`, `Unit@event` or the template
    def trail_step_title(step) = step.title

    # @param step [LifecycleBuilder::Step]
    # @return [ActiveSupport::SafeBuffer] the step's unit page (at its method line when known)
    def trail_step_link(step)
      identifier, type = step.identity
      title = breakable(trail_step_title(step))
      if step.type == 'model_event'
        return link_to(title, woods_map.unit_lifecycle_path(type: type, identifier: identifier))
      end
      return title unless current_repository.graph_node(identifier, type: type)

      method_or_unit_link(identifier, step.method_name, type: type, label: title)
    end

    # @param step [LifecycleBuilder::Step]
    # @return [ActiveSupport::SafeBuffer, nil] how a step the flow did not
    #   reach by an operation was added: an inferred model event or a graph hop
    def trail_step_note(step)
      case step.via
      when :inferred
        tag.span(" save implies #{step.title}: the model and event the Passage ladder reads from #{step.caller}",
                 class: 'dim')
      when :graph then tag.span(' from a job_enqueue edge, no call site in the flow', class: 'dim')
      end
    end

    # @param board [TrailBoard]
    # @param identity [Array(String, String)] identifier and type
    # @return [ActiveSupport::SafeBuffer] a link that pins or unpins the unit
    def trail_pin_toggle(board, identity)
      pin = TrailBoard::Pin.new(identifier: identity.first, type: identity.last)
      if board.pinned?(pin)
        link_to('unpin', trail_board_path(board.without_pin(pin)), class: 'tool',
                                                                   'aria-label': "Unpin #{identity.first}")
      elsif board.pins.size < TrailBoard::MAX_PINS
        link_to('pin', trail_board_path(board.with_pin(pin)), class: 'tool', 'aria-label': "Pin #{identity.first}")
      end
    end

    # @param hop [LifecycleBuilder::Hop]
    # @return [ActiveSupport::SafeBuffer] the async boundary's label
    def trail_hop_text(hop)
      where = hop.file ? code_line_link(hop.file, hop.line) : nil
      safe_join(['⇒ async hop, new process: ', trail_entry_link(hop.label),
                 (hop.from ? safe_join([' from ', trail_entry_link(hop.from)]) : nil),
                 " (#{hop.mechanism}", (where ? safe_join([', ', where]) : nil), ')'].compact)
    end

    # Link an entry label like `Unit#method` to the method line or unit page when indexed.
    #
    # @param label [String]
    # @return [ActiveSupport::SafeBuffer, String]
    def trail_entry_link(label)
      text = label.to_s
      identifier, method_name = text.split('#', 2)
      return ERB::Util.html_escape(text) if identifier.blank?

      method_or_unit_link(identifier, method_name, label: text)
    end

    # Syntax-highlight and link published reference spans inside a walkthrough code excerpt.
    #
    # @param card [Hash] one {WoodsMap::TrailWalkthrough} card
    # @return [ActiveSupport::SafeBuffer]
    def trail_walkthrough_html(card)
      excerpt = card[:excerpt].to_s
      language = WoodsMap::Highlighter.language_for(card[:unit]&.dig('file_path'))
      refs = walkthrough_references(card[:unit], excerpt, truncated: card[:truncated])
      unit_path = ->(id, type) { woods_map.unit_path(type: type, identifier: id) }
      html = WoodsMap::Highlighter.lines(excerpt, language: language, references: refs,
                                                  unit_path: unit_path).join("\n")
      safe_join([html.html_safe, (excerpt.end_with?("\n") ? "\n" : '')]) # rubocop:disable Rails/OutputSafety -- Highlighter escapes every input and emits only its own tags
    end

    private

    def walkthrough_references(unit, excerpt, truncated:)
      return {} unless unit && current_repository && excerpt.present?

      composite = WoodsMap::CompositeSource.new(unit)
      rows = (composite.file_lines.presence || composite.lines).first(excerpt.lines.size)
      rows.pop if truncated && rows.any?
      links = WoodsMap::References.new(current_repository, unit).by_source_line(rows)
      rows.each_with_index.to_h { |row, index| [index + 1, links.fetch(row.number, [])] }
    rescue StandardError
      {}
    end

    # @param flag [TrailFlags::Flag]
    # @return [ActiveSupport::SafeBuffer]
    def trail_flag_text(flag)
      safe_join([flag.text, (safe_join([': ', flow_candidates(flag.candidates)]) if flag.candidates)].compact)
    end

    # @param flag [TrailFlags::Flag]
    # @return [ActiveSupport::SafeBuffer]
    def trail_flag_chip(flag)
      kind = WoodsMap::TrailFlags.neutral?(flag) ? :idle : { warn: :failed }.fetch(flag.severity, :warn)
      render('woods_map/components/status_chip', kind: kind, label: trail_flag_label(flag.rule))
    end
  end
end
