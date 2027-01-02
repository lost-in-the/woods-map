# frozen_string_literal: true

module WoodsMap
  # Export the union of the displayed witness paths. A filtered intermediate
  # is still part of the path to a visible endpoint.
  class BlastMermaid
    RESERVED = %w[end class classDef subgraph graph click linkStyle style flowchart call href
                  _self _top _parent _blank].freeze
    private_constant :RESERVED

    def initialize(focus, affected)
      @focus = focus
      @steps = affected.flat_map(&:typed_path).uniq
      @nodes = (focus + @steps.map { |step| step.last(2) }).uniq
      @names = @nodes.map(&:first).tally
      @ids = node_ids
    end

    # @return [String] one declaration per typed unit
    def render
      lines = ['flowchart LR']
      @nodes.each { |key| lines << "  #{@ids.fetch(key)}[\"#{label(*key)}\"]" }
      @steps.each do |from, source_type, via, to, target_type|
        lines << "  #{@ids.fetch([from, source_type])} -- #{via} --> #{@ids.fetch([to, target_type])}"
      end
      lines << '  classDef focus stroke-width:3px' if @focus.any?
      @focus.each { |key| lines << "  class #{@ids.fetch(key)} focus" }
      lines.join("\n")
    end

    private

    # Reserve existing names before assigning generated IDs, including
    # identifiers that happen to look like generated IDs themselves.
    def node_ids
      index = 0
      @nodes.index_with do |id, _type|
        next id if @names[id] == 1 && id.match?(/\A[A-Za-z_]\w*\z/) && RESERVED.exclude?(id)

        index += 1
        index += 1 while @names.key?("wm_#{index}")
        "wm_#{index}"
      end
    end

    def label(id, type)
      text = @names[id] > 1 ? "#{id} (#{type})" : id
      text.gsub('"', '#quot;').gsub('<', '#lt;').gsub('>', '#gt;').gsub(/[\r\n]+/, ' ')
    end
  end
end
