# frozen_string_literal: true

module WoodsMap
  # The landing and status page: codebase entry points (search, browse by type,
  # top connected hubs) above the pinned generation's diagnostics and host facts.
  class StatusController < ApplicationController
    HUBS_SHOWN = 6

    def show
      with_repository do |repository|
        @status = repository.status
        @reader_revision = repository.reader_revision
        @freshness = repository.freshness
        @retention = repository.retention
        @hubs = top_hubs(repository)
        @type_counts = type_counts_for(repository)
        @files_sheet = true
      end
    end

    private

    def type_counts_for(repository)
      repository.unit_listing.transform_values(&:size).select { |_, n| n.positive? }.sort_by { |_, n| -n }
    end

    def top_hubs(repository)
      all = Array(repository.graph_analysis['hubs']).filter_map do |hub|
        identifier = hub['identifier']
        type = repository.graph_node(identifier)&.dig('type')
        type && { identifier: identifier, type: type, dependents: hub['dependent_count'].to_i }
      end
      qualified = all.select { |hub| hub[:dependents] >= WoodsMap::TrailFlags::MIN_HUB_DEPENDENTS }
      (qualified.any? ? qualified : all.first(3)).first(HUBS_SHOWN)
    rescue StandardError
      []
    end
  end
end
