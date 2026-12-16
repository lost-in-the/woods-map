# frozen_string_literal: true

module WoodsMap
  # Escaped, structured evidence from the range report, retaining nested context.
  module ImpactHelper
    # @param value [Object] string-keyed JSON value supplied by Woods
    # @return [ActiveSupport::SafeBuffer] nested facts, including explicit nulls
    def impact_evidence(value)
      case value
      when Hash
        impact_facts(value)
      when Array
        return tag.span('No records returned', class: 'mut') if value.empty?

        tag.ul(safe_join(value.map { |item| tag.li(impact_evidence(item)) }))
      when NilClass
        tag.span('Unavailable', class: 'mut')
      else
        ERB::Util.html_escape(value.to_s)
      end
    end

    # @param parameters [Hash] authoritative normalized query options
    # @return [ActiveSupport::SafeBuffer] nil filters mean unrestricted, not unknown
    def impact_parameters(parameters)
      filters = parameters.dup
      %w[types via].each { |key| filters[key] = 'Unrestricted' if filters.key?(key) && filters[key].nil? }
      impact_evidence(filters)
    end

    # A report record's typed identity: a link when it names a unit of the
    # pinned generation, otherwise escaped text with its endpoint generation
    # (historical identities have no current-source links).
    #
    # @param record [Hash] identifier, type and optionally generation
    # @param report [WoodsMap::RangeReport]
    # @param generation [Integer, nil] the record's generation, when it carries none
    # @param since [Integer, nil] link with ?since=gen:N to light the unit's changes
    # @return [ActiveSupport::SafeBuffer]
    def impact_identity(record, report, generation: record['generation'], since: nil)
      identifier = record['identifier'].to_s
      type = record['type'].to_s
      name = breakable(WoodsMap::PlainWords.unit_name(identifier, type))
      if report.current?(record, generation: generation)
        params = since ? { since: "gen:#{since}" } : {}
        return link_to(name, woods_map.unit_path(type: type, identifier: identifier, **params))
      end

      safe_join([name, (generation ? layer_chip("gen #{generation}") : nil)].compact, ' ')
    end

    # Tab labels of both Impact pages in the product vocabulary; the URL keeps its lens.
    IMPACT_LENS_LABELS = { 'risks' => 'Warnings', 'unknown' => 'Missing data' }.freeze

    # @param lens [String] an Impact lens
    # @return [String] its tab label
    def impact_lens_label(lens)
      IMPACT_LENS_LABELS.fetch(lens.to_s) { lens.to_s.capitalize }
    end

    # @param record [Hash] a record with endpoint and generation
    # @return [String] where the record comes from: "to, gen 42"
    def impact_context(record)
      [record['endpoint'], record['generation'] && "gen #{record['generation']}"].compact.join(', ').presence ||
        'unavailable'
    end

    # @param value [Object] a weight or nil
    # @return [ActiveSupport::SafeBuffer, String] three places, or "unavailable" (never zero)
    def impact_weight(value)
      value.is_a?(Numeric) ? format('%.3f', value) : tag.span('unavailable', class: 'mut')
    end

    # @param path [Hash] one witness path: root and edges
    # @return [ActiveSupport::SafeBuffer] the edges as "source via → target", root last
    def impact_path(path)
      edges = Array(path['edges']).map { |edge| impact_edge(edge) }
      edges.any? ? safe_join(edges, tag.br) : tag.span('no edges recorded', class: 'mut')
    end

    # @param added [Integer, nil]
    # @param removed [Integer, nil]
    # @return [String] "+2 −1", "+14" or "−3", the board's count shorthand; "0" when neither moved
    def line_delta(added, removed)
      parts = [("+#{added}" if added.to_i.positive?), ("−#{removed}" if removed.to_i.positive?)].compact
      parts.empty? ? '0' : parts.join(' ')
    end

    # @param added [Integer, nil]
    # @param removed [Integer, nil]
    # @return [ActiveSupport::SafeBuffer] semantic green/red line-count shorthand
    def line_delta_html(added, removed)
      parts = [
        (tag.span("+#{added}", class: 'delta-add') if added.to_i.positive?),
        (tag.span("−#{removed}", class: 'delta-del') if removed.to_i.positive?)
      ].compact
      parts.empty? ? tag.span('0', class: 'mut') : safe_join(parts, ' ')
    end

    # One page of a long list (records, the page and its neighbours).
    ImpactPage = Struct.new(:records, :number, :pages, :total, :size, :param, keyword_init: true) do
      # @return [Integer] the position of the page's last record
      def last
        [number * size, total].min
      end

      # @return [String] "201–400 of 3412"
      def label
        "#{((number - 1) * size) + 1}–#{last} of #{total}"
      end

      # @return [Array(Integer, String), nil] the previous page and its link text
      def previous
        [number - 1, "← previous #{size}"] if number > 1
      end

      # @return [Array(Integer, String), nil] the next page and its link text
      def following
        [number + 1, "next #{[size, total - last].min} →"] if number < pages
      end
    end

    # One page of a long list, the page number read from +param+ (1-based,
    # clamped), so a range of thousands of records renders a bounded page.
    #
    # @param records [Array]
    # @param param [Symbol] the query parameter that carries the page
    # @param size [Integer] records per page
    # @param at [Integer, nil] a record position whose page is the default
    # @return [ImpactPage]
    def impact_page(records, param, size, at: nil)
      pages = [(records.size + size - 1) / size, 1].max
      requested = params[param].presence || (at && ((at / size) + 1))
      number = requested.to_i.clamp(1, pages)
      ImpactPage.new(records: records.slice((number - 1) * size, size) || [], number: number, pages: pages,
                     total: records.size, size: size, param: param.to_s)
    end

    # "201–400 of 3412" with previous and next links that keep the rest of the query.
    #
    # @param page [ImpactPage]
    # @param anchor [String] the section the links return to
    # @return [ActiveSupport::SafeBuffer, nil] nil when everything fits on one page
    def impact_pager(page, anchor)
      return nil if page.pages <= 1

      links = [page.previous, page.following].compact.map do |number, text|
        link_to(text, "#{request.path}?#{request.query_parameters.merge(page.param => number).to_query}##{anchor}")
      end
      tag.p(safe_join([page.label, *links], ' · '), class: 'cap pager')
    end

    private

    def impact_edge(edge)
      source = edge['source'] || {}
      target = edge['target'] || {}
      safe_join([unit_link(source['identifier'].to_s, source['type'].presence), ' ',
                 tag.span(edge['via'].to_s.presence || 'unknown', class: 'mut'), ' ',
                 tag.span('→', class: 'ar'), ' ',
                 unit_link(target['identifier'].to_s, target['type'].presence)])
    end

    def impact_facts(value)
      id_type = value['identifier'].is_a?(String) && value['type'].is_a?(String) ? value['type'] : nil
      facts = value.map do |key, item|
        rendered = key == 'identifier' && id_type ? unit_link(item.to_s, id_type) : impact_evidence(item)
        safe_join([tag.dt(key.tr('_', ' ')), tag.dd(rendered)])
      end
      tag.dl(safe_join(facts), class: 'det impact-evidence')
    end
  end
end
