# frozen_string_literal: true

module WoodsMap
  # Absolute links the map hands out, explicit Share menu handoff previews, and
  # a diagram as a pull-request comment (D-25, woods-map#76). Every absolute
  # link starts at {#public_base_url}.
  module ShareHelper
    # Explicit allowlist of Woods Map view and scope query parameters that may
    # travel in a shared focus URL. Auth tokens, return/redirect parameters, and
    # arbitrary private parameters are excluded by default. `gen` is admitted
    # only on routes that actually consume it (Trail and unit History).
    SHARED_QUERY_PARAMS = %w[
      action_name all apage author blast by centre chunk columns commits cpage
      depth direction entry event flow focus focus_type from group hops in lens
      mode mediated page pin q range show since size span tab to top_level type types
      units via view week
    ].freeze

    EXCLUDED_SUMMARY = 'Private local notes, browser Back state, auth tokens, and return parameters.'

    # @return [String] `config.public_url`, else the request's origin
    def public_base_url
      WoodsMap::PublicUrl.base(request)
    end

    # @param path [String] an engine path, such as a `.mmd` route's
    # @return [String] the absolute URL reviewers can open
    def public_url_for(path)
      "#{public_base_url}#{path}"
    end

    # The sanitized absolute focus URL for sharing: the request's raw path plus
    # only admitted view/scope query parameters, never carrying tokens, return
    # targets, or arbitrary private parameters.
    #
    # @return [String]
    def share_focus_url
      query = shared_query_parameters
      raw_path = request.original_fullpath.split('?', 2).first
      "#{public_base_url}#{raw_path}#{"?#{query.to_query}" if query.any?}"
    end

    # Structured handoff preview for `shared/_share.html.erb` under D-25: exact
    # shared URL, admitted scope parameters, pinned snapshot with route-aware
    # reapplication semantics, explicit exclusions, and count of stripped query
    # parameters.
    #
    # @param unretained_generation [Integer, String, nil] requested generation that was evicted
    # @return [Hash{Symbol => Object}]
    def share_preview(unretained_generation: nil)
      query = shared_query_parameters
      stripped = request.query_parameters.keys - query.keys
      {
        url: share_focus_url,
        scope: share_scope_summary(query),
        snapshot: share_snapshot_label,
        snapshot_note: share_snapshot_note(query, unretained_generation),
        excluded: EXCLUDED_SUMMARY,
        stripped_count: stripped.size
      }
    end

    # The comment for one diagram panel: its text, the page's focus URL, the
    # generation this request reads and, when the panel has one, its `.mmd` URL.
    #
    # @param text [String] the Mermaid text the panel draws
    # @param name [String] what the diagram shows
    # @param url [String, nil] the panel's `.mmd` path
    # @return [WoodsMap::PrComment::Comment]
    def pr_comment(text, name:, url: nil)
      WoodsMap::PrComment.build(text, name: name, focus_url: share_focus_url,
                                      generation: current_repository&.generation_number,
                                      mmd_url: url && public_url_for(url))
    end

    private

    def shared_query_parameters
      allowed = SHARED_QUERY_PARAMS.dup
      allowed << 'gen' if trail_route? || unit_history_route?
      allowed << 'component' if landscape_components_route?
      request.query_parameters.slice(*allowed)
    end

    def landscape_components_route?
      tab = request.path_parameters[:tab]
      controller_name == 'landscape' && action_name == 'show' && (tab.nil? || tab == 'components')
    end

    def trail_route?
      controller_name == 'trails'
    end

    def unit_history_route?
      controller_name == 'units' && action_name == 'history'
    end

    def saved_impact_route?
      controller_name == 'impact' && action_name == 'saved'
    end

    def share_scope_summary(query)
      return 'This page only (no query filters)' if query.empty?

      query.flat_map do |key, value|
        Array(value).map { |item| "#{key}=#{item}" }
      end.join(', ')
    end

    def share_snapshot_label
      return 'No indexed snapshot' unless current_repository

      gen = current_repository.generation_number
      sha = current_repository.generation_facts['git_sha'].to_s
      return "gen #{gen}" if sha.empty? || sha == 'unknown'

      "gen #{gen} · #{sha[0, 7]}"
    end

    def share_snapshot_note(query, unretained_generation)
      return 'This link opens the stored comparison by its report ID.' if saved_impact_route?
      return 'No indexed snapshot is published yet.' unless current_repository

      requested_gen = query['gen'].to_s.strip
      return trail_snapshot_note(requested_gen, unretained_generation) if trail_route?
      return unit_history_snapshot_note(requested_gen) if unit_history_route? && !requested_gen.empty?

      'Reapplied on opening against the current snapshot, not a frozen copy.'
    end

    def trail_snapshot_note(requested_gen, unretained_generation)
      if unretained_generation
        "Requested gen #{unretained_generation} is not retained. " \
          "Viewing current gen #{current_repository.generation_number}."
      elsif requested_gen.empty?
        'Reapplied on opening against the current snapshot, not a frozen copy.'
      else
        "URL requests gen #{requested_gen} when retained. If evicted, opening falls back to the current snapshot."
      end
    end

    def unit_history_snapshot_note(requested_gen)
      'Reapplied on opening against the current snapshot, not a frozen copy. ' \
        "On unit History, gen #{requested_gen} filters commits and does not switch snapshots."
    end
  end
end
