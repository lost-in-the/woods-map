# frozen_string_literal: true

module WoodsMap
  # Export the union of the displayed witness paths. A filtered intermediate
  # is still part of the path to a visible endpoint.
  class BlastMermaid
    RESERVED = %w[end class classDef subgraph graph click linkStyle style flowchart call href
                  _self _top _parent _blank].freeze
    private_constant :RESERVED

    def initialize(focus, affected, graph, reached)
      @focus = focus
      @steps = affected.flat_map(&:typed_path).uniq
      @nodes = (focus + @steps.map { |step| step.last(2) }).uniq
      @names = @nodes.map(&:first).tally
      @ids = node_ids
      @possible = possible_steps(graph, reached)
    end

    # @return [String] one declaration per typed unit
    def render
      lines = ['flowchart LR']
      @nodes.each { |key| lines << "  #{@ids.fetch(key)}[\"#{label(*key)}\"]" }
      @steps.each do |step|
        from, source_type, via, to, target_type = step
        via = "possible #{via}" if @possible.include?(step)
        lines << "  #{@ids.fetch([from, source_type])} -- #{via} --> #{@ids.fetch([to, target_type])}"
      end
      lines << '  classDef focus stroke-width:3px' if @focus.any?
      @focus.each { |key| lines << "  class #{@ids.fetch(key)} focus" }
      lines.join("\n")
    end

    private

    # A primary node is a fallback for older records. Qualify the edge
    # itself so the warning survives filters and shared path prefixes.
    def possible_steps(graph, reached)
      variants = ambiguous_names(graph, reached)
      @steps.group_by(&:first).each_with_object(Set.new) do |(id, steps), possible|
        records = Array(graph.dig('reverse_via', id)).group_by { |edge| edge['source'] }
        ambiguous = variants.include?(id)
        steps.each do |step|
          possible << step if assumed?(step, records.fetch(step[3], []), ambiguous, graph)
        end
      end
    end

    def ambiguous_names(graph, reached)
      types = Hash.new { |hash, id| hash[id] = Set.new }
      @focus.each { |id, type| types[id] << type }
      reached.each { |unit| types[unit.identifier] << unit.type }
      add_index_types(types, graph)
      types.select { |_, names| names.size > 1 }.keys.to_set
    end

    def add_index_types(types, graph)
      Array(graph['variants']).each { |item| types[item['identifier']] << item['type'] }
      index = graph.fetch('type_index', {})
      index.each { |type, ids| ids.each { |id| types[id] << type if types.key?(id) } }
    end

    def assumed?(step, records, ambiguous, graph)
      from, from_type, _, to, to_type = step
      matches = records.select do |edge|
        next unless (edge['type'].presence || graph.dig('nodes', from, 'type').to_s) == from_type

        (edge['source_type'].presence || graph.dig('nodes', to, 'type').to_s) == to_type
      end
      matches.group_by { |edge| edge['via'] }.any? do |_, mechanisms|
        mechanisms.all? { |edge| edge['source_type'].blank? || (ambiguous && edge['type'].blank?) }
      end
    end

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
