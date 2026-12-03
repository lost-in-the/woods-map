# frozen_string_literal: true

module WoodsMap
  # Why a warning on the Impact overview needs review, in one or two short active sentences
  # (docs/design/PRODUCT_LANGUAGE.md, Part 4 pattern 2). It reads only what the risk record
  # holds through ImpactRisks' readers, and says so when the record holds no detail. It never
  # names the artifact a record came from.
  module RiskReasons
    module_function

    # @param row [WoodsMap::ImpactRisks::Row]
    # @param changed [Array<Array(String, String)>, nil] the report's changed units, identifier and type
    # @param affected [Array<Array(String, String)>, nil] the report's affected units, identifier and type
    # @return [String]
    def for(row, changed: nil, affected: nil)
      name = row.unit.is_a?(Hash) ? row.unit['identifier'].to_s : ''
      case row.kind.to_s
      when 'hub' then hub(row, name, hub_scope(row, changed, affected))
      when 'cycle' then cycle(row)
      when 'bridge'
        "#{name.presence || 'This unit'} joins two parts of the dependency graph. A change here can reach both parts."
      when 'callback_side_effect_change', 'callback' then callback(row)
      else 'Woods recorded this warning without more detail.'
      end
    end

    # @param row [WoodsMap::ImpactRisks::Row] one hub, or every hub folded into one row
    # @param name [String] the hub with the widest reach
    # @return [String]
    def hub(row, name, scope)
      count = ImpactRisks.dependent_count(row)
      lead = count ? "#{count} #{'unit'.pluralize(count.to_i)} use #{name}." : "Many units use #{name}."
      return "#{lead} A change here reaches all of them." if row.count.to_i <= 1

      "#{scope} #{name} has the widest reach: #{lead.delete_suffix('.')}."
    end

    # How the folded hubs stand in the comparison: how many changed and how many the changes
    # reach, never implying that every hub changed. Without the report's units, a neutral count.
    #
    # @return [String]
    def hub_scope(row, changed, affected)
      hubs = "#{row.count.to_i} key #{'unit'.pluralize(row.count.to_i)}"
      moved, reached = hub_split(row, changed, affected)
      return "#{hubs} are in this comparison." if moved.nil?
      return "#{hubs} are affected." if moved.zero?
      return "#{hubs} changed." if reached.zero?

      "#{hubs}: #{moved} changed, #{reached} affected."
    end

    # @return [Array(Integer, Integer), nil] the folded hubs that changed and those the changes reach;
    #   nil without the report's units, or when a hub is neither
    def hub_split(row, changed, affected)
      return nil if changed.nil?

      keys = Array(row.units).grep(Hash).map { |unit| [unit['identifier'].to_s, unit['type'].to_s] }
      moved, rest = keys.partition { |key| changed.include?(key) }
      return nil unless keys.size == row.count.to_i && rest.all? { |key| Array(affected).include?(key) }

      [moved.size, rest.size]
    end

    # @param row [WoodsMap::ImpactRisks::Row]
    # @return [String]
    def cycle(row)
      path = ImpactRisks.cycle_path(row)
      return 'This unit is part of a dependency cycle.' if path.empty?

      chain = path.first(6).join(' → ')
      return "Part of a dependency cycle: #{chain}." if row.count.to_i <= 1

      "Part of #{row.count} dependency cycles, such as #{chain}."
    end

    # @param row [WoodsMap::ImpactRisks::Row]
    # @return [String]
    def callback(row)
      change = ImpactRisks.callback_changes(row).first
      return 'Callback side effects changed since the earlier snapshot.' unless change

      callback = [change['type'], change['filter']].compact.join(' ')
      "Callback side effects changed: #{[callback, effects(change).presence].compact.join(' ')}."
    end

    # @param change [Hash] one callback as Woods recorded it
    # @return [String] what it writes and enqueues, or an empty string
    def effects(change)
      side = change['side_effects'].is_a?(Hash) ? change['side_effects'] : {}
      writes = Array(side['columns_written']).first(3)
      jobs = Array(side['jobs_enqueued']).first(2)
      parts = []
      parts << "writes #{writes.join(', ')}" if writes.any?
      parts << "enqueues #{jobs.join(', ')}" if jobs.any?
      parts.join(' and ')
    end
  end
end
