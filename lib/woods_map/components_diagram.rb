# frozen_string_literal: true

module WoodsMap
  # Focused Mermaid flowchart for the Landscape Structure tab. Small apps draw
  # every group; large monoliths draw the most-coupled groups (up to LIMIT) so
  # the diagram stays legible instead of refusing to render, and can hide the
  # ungrouped bucket (e.g. `(top level)`) to reveal cross-feature links.
  class ComponentsDiagram
    LIMIT = 18

    # @param components [WoodsMap::Components]
    # @param hide_ungrouped [Boolean]
    def initialize(components, hide_ungrouped: false)
      @components = components
      @hide_ungrouped = hide_ungrouped
    end

    attr_reader :hide_ungrouped

    # @return [Boolean] whether the current grouping has an ungrouped bucket to toggle
    def ungrouped_present?
      ungrouped_name = Components::UNGROUPED[@components.group]
      @components.components.any? { |c| c.name == ungrouped_name }
    end

    # @return [String] name of the ungrouped bucket for this grouping
    def ungrouped_name
      Components::UNGROUPED[@components.group]
    end

    # @return [Array<Components::Component>] groups drawn in the diagram
    def drawn_components
      @drawn_components ||= select_components
    end

    # @return [Array<Components::Relationship>] relationships drawn in the diagram
    def drawn_relationships
      @drawn_relationships ||= begin
        names = drawn_components.to_set(&:name)
        @components.relationships.select { |r| names.include?(r.from) && names.include?(r.to) }
      end
    end

    # @return [Boolean] true when the diagram shows a focused subset of all groups
    def focused?
      drawn_components.size < @components.components.size
    end

    # @return [String, nil] plain-language note explaining focus/filtering, or nil
    def scope_note
      total = @components.components.size
      shown = drawn_components.size
      if hide_ungrouped && drawn_relationships.empty?
        return "No direct links between named groups without #{ungrouped_name}. " \
               "Show #{ungrouped_name} to see links into top-level code."
      end
      return nil unless focused?

      truncated = eligible_components.size - shown
      if truncated.zero?
        return "Showing all #{shown} named groups (#{ungrouped_name} hidden). The table below lists all #{total}."
      end

      extra = hide_ungrouped && ungrouped_present? ? ", excluding #{ungrouped_name}" : ''
      "Showing top #{shown} of #{total} groups by links#{extra}. " \
        "The table below lists all #{total} (#{truncated} smaller)."
    end

    # @return [String, nil] refusal only when hiding ungrouped leaves nothing to draw
    def refusal
      return nil if drawn_components.any? && (!hide_ungrouped || drawn_relationships.any?)

      scope_note || 'No links between groups to draw.'
    end

    # @return [String] Mermaid flowchart for the drawn groups
    def mermaid
      by_name = drawn_components.index_by(&:name)
      lines = ['flowchart LR']
      lines.concat(drawn_components.map { |c| node_line(c) })
      lines.concat(drawn_relationships.map { |r| arrow_line(by_name, r) })
      lines.join("\n")
    end

    private

    def node_line(component)
      n = component.members.size
      label = "#{component.name} · #{n}\u00A0#{'unit'.pluralize(n)}"
      %(  #{component.id}["#{escape(label)}"])
    end

    def arrow_line(by_name, relationship)
      connector = relationship.edges >= 10 ? '==>' : '-->'
      from_id = by_name[relationship.from].id
      to_id = by_name[relationship.to].id
      %(  #{from_id} #{connector}|"#{escape(arrow_label(relationship))}"| #{to_id})
    end

    def select_components
      pool = eligible_components
      return pool if pool.size <= LIMIT

      weights = edge_weights(pool)
      pool.sort_by { |c| [-weights[c.name], -c.members.size, c.name] }.first(LIMIT)
    end

    def eligible_components
      return @components.components unless hide_ungrouped

      @components.components.reject { |c| c.name == ungrouped_name }
    end

    def edge_weights(pool)
      names = pool.to_set(&:name)
      weights = Hash.new(0)
      @components.relationships.each do |r|
        next unless names.include?(r.from) && names.include?(r.to)

        weights[r.from] += r.edges
        weights[r.to] += r.edges
      end
      weights
    end

    def arrow_label(relationship)
      n = relationship.edges
      "#{n} #{'link'.pluralize(n)}#{', undeclared' if relationship.undeclared}"
    end

    def escape(value)
      value.to_s.gsub('"', '#quot;').gsub('<', '#lt;').gsub('>', '#gt;')
    end
  end
end
