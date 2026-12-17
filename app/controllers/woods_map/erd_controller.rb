# frozen_string_literal: true

module WoodsMap
  # The whole database by chunk (B6-ERD): one chunk drawn at a time, under
  # the ER table budget (R-4), with paginated database findings. The route
  # takes a chunk number or `?focus=<table>`; `by` and `columns` are closed
  # choices.
  class ErdController < ApplicationController
    FINDINGS_PER_PAGE = 50

    def show
      with_repository do |repository|
        next render_chunk_mermaid(repository) if mermaid_request?

        @freshness = repository.freshness
        @files_sheet = true
        @nav = primary_nav(:schema)
        choose_views
        @erd = WoodsMap::Erd.for(repository)
        resolve_chunk
        @findings_page = WoodsMap::ListPage.new(@erd.findings.to_a, params[:page], per: FINDINGS_PER_PAGE)
        next render(:show) if @chunk || @erd.tables.empty?

        render :missing, status: :not_found
      end
    end

    private

    def resolve_chunk
      resolve_focus
      @chunk = if params[:chunk].present?
                 @erd.chunk(@by, params[:chunk].to_i)
               elsif @focus_table
                 @erd.chunk_for_table(@by, @focus_table.name)
               else
                 default_chunk
               end
      return unless @focus_table

      @focus_table = nil unless @chunk&.tables&.include?(@focus_table.name)
    end

    def resolve_focus
      raw_focus = params[:focus].to_s.strip
      focus_name = raw_focus.delete_prefix('table:')
      return if focus_name.blank?

      @focus_table = @erd.table_named(focus_name)
      @focus_missing = raw_focus unless @focus_table
    end

    def default_chunk
      @erd.chunks(@by).max_by { |c| [c.tables.size, c.label == 'Ungrouped' ? 1 : 0, -c.number] }
    end

    # One chunk's erDiagram text (D-25): `/woods/erd.mmd?chunk=N`, with the same closed choices.
    def render_chunk_mermaid(repository)
      choose_views
      erd = WoodsMap::Erd.for(repository)
      number = params.fetch(:chunk, 1).to_s
      chunk = erd.chunk(@by, number.match?(/\A[1-9][0-9]{0,5}\z/) ? number.to_i : 0)
      return render_text(:not_found, "No group #{number} by #{@by}. There are #{erd.chunks(@by).size}.") unless chunk

      render_mermaid(erd.mermaid(chunk, columns: @columns), name: "erd #{chunk.number} #{chunk.label}")
    end

    # The closed choices: an unknown value is the default, never an error.
    def choose_views
      @by = WoodsMap::Erd::GROUPINGS.include?(params[:by]) ? params[:by] : WoodsMap::Erd::GROUPINGS.first
      @columns = WoodsMap::Erd::COLUMN_MODES.include?(params[:columns]) ? params[:columns] : 'keys'
    end
  end
end
