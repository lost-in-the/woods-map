# frozen_string_literal: true

module WoodsMap
  # Helpers for LSP-style method-line links and clickable marginalia references.
  module CodeLinksHelper
    # Link a method name to its published definition line in +identifier+ or its defining concern.
    #
    # @param identifier [String]
    # @param method_name [String, nil]
    # @param type [String, nil]
    # @param label [String, nil]
    # @param kind [String] span kind passed to {WoodsMap::MethodLine}
    # @return [ActiveSupport::SafeBuffer, String]
    def method_unit_link(identifier, method_name, type: nil, label: nil, kind: 'callback_method')
      text = label || method_name.to_s
      target = resolve_method_target(identifier, method_name, type: type, kind: kind)
      return ERB::Util.html_escape(text) unless target

      link_to(text, woods_map.unit_path(type: target[:type], identifier: target[:identifier],
                                        anchor: "L#{target[:line]}"))
    end

    # Like {#method_unit_link}, falling back to linking the unit itself when no method line is published.
    #
    # @param identifier [String]
    # @param method_name [String, nil]
    # @param type [String, nil]
    # @param label [String, nil]
    # @param kind [String]
    # @return [ActiveSupport::SafeBuffer, String]
    def method_or_unit_link(identifier, method_name, type: nil, label: nil, kind: 'callback_method')
      text = label || method_name.to_s
      target = resolve_method_target(identifier, method_name, type: type, kind: kind)
      return unit_link(identifier, type, label: text) unless target

      link_to(text, woods_map.unit_path(type: target[:type], identifier: target[:identifier],
                                        anchor: "L#{target[:line]}"))
    end

    # Render a marginalia note's text with any resolved target class or caller links.
    #
    # @param note [WoodsMap::Marginalia::Note]
    # @return [ActiveSupport::SafeBuffer]
    def marginalia_note_html(note)
      return inject_marginalia_links(note.text, note.links) if note.links.present?
      return ERB::Util.html_escape(note.text) if note.link.blank?

      linked = unit_link(note.link, note.link_type)
      return ERB::Util.html_escape(note.text) unless linked.include?('<a ') && note.text.include?(note.link)

      before, after = note.text.split(note.link, 2)
      safe_join([before, linked, after])
    end

    private

    def resolve_method_target(identifier, method_name, type:, kind:)
      repo = current_repository
      resolved_type = type || Array(repo&.identifier_types(identifier)).first
      return nil unless repo && resolved_type && method_name.present?

      unit = repo.unit(identifier, type: resolved_type)
      unit && WoodsMap::MethodLine.new(repo, unit).call(method_name.to_s, kind: kind)
    rescue IOError
      nil
    end

    def inject_marginalia_links(text, links)
      parts = []
      rest = text.to_s
      links.each do |label, href|
        before, after = rest.split(label, 2)
        next unless after

        parts << before << link_to(label, href)
        rest = after
      end
      parts << rest
      safe_join(parts)
    end
  end
end
