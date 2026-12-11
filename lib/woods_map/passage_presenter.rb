# frozen_string_literal: true

module WoodsMap
  # View-model behind the Request flow (Passage) tab (#206).
  #
  # Keeps filter partitioning, warning/flag derivation, flow-gap lookup and
  # container-flow preparation out of +passage.html.erb+ so the template stays
  # declarative and every derived count or predicate is unit-testable in Ruby.
  class PassagePresenter
    # Published callback origin => [row label, plain-language explanation].
    HIDDEN_ORIGINS = {
      'framework' => ['framework', 'hidden (Rails filters and procs)'],
      'gem' => ['gem', 'procs hidden'],
      'app' => ['app', 'procs not listed'],
      'unknown' => ['unknown', 'hidden, origin unknown']
    }.freeze

    attr_reader :passage, :repository, :identifier, :ladder, :ladder_model, :ladder_event

    # @param passage [WoodsMap::Passage]
    # @param repository [WoodsMap::Repository]
    # @param identifier [String] controller or mailer identifier
    # @param ladder [WoodsMap::Lifecycle, nil]
    # @param ladder_model [Hash, nil]
    # @param ladder_event [String, nil]
    # @param ladder_linked [Boolean]
    def initialize(passage, repository:, identifier:, ladder: nil, ladder_model: nil, ladder_event: nil, # rubocop:disable Metrics/ParameterLists
                   ladder_linked: false)
      @passage = passage
      @repository = repository
      @identifier = identifier
      @ladder = ladder
      @ladder_model = ladder_model
      @ladder_event = ladder_event
      @ladder_linked = ladder_linked
    end

    delegate :resolved?, :facts, :missing_template_facts, :unresolved_renders, :coverage_complete?, to: :@passage

    # @return [Boolean] whether the published action flow links the ladder's model event
    def ladder_linked? = @ladder_linked

    # @return [Array<PassageFilter>] filters that apply to the selected action
    def applying = @applying ||= @passage.filters_for

    # @return [Array<PassageFilter>]
    def before = @before ||= applying.select { |f| f.kind == 'before' }

    # @return [Array<PassageFilter>]
    def after = @after ||= applying.select { |f| f.kind == 'after' }

    # @return [Array<PassageFilter>]
    def around = @around ||= applying.select { |f| f.kind == 'around' }

    # @return [Array<PassageFilter>]
    def before_and_around = @before_and_around ||= before + around

    # @return [Array<PassageFilter>]
    def skipped = @skipped ||= @passage.filters - applying

    # @return [String]
    def chain_chip = resolved? ? 'resolved chain' : 'declared'

    # @return [String]
    def skipped_label = resolved? ? 'skipped' : 'not declared'

    # @return [Array<PassageTemplates::Template>]
    def action_templates = @action_templates ||= @passage.action_templates

    # @return [Array<PassageTemplates::Template>]
    def partials = @partials ||= @passage.templates - action_templates

    # @return [Boolean]
    def partials_shown? = @passage.templates.any? { |t| t.role == 'partial' }

    # @return [Array<String>]
    def ivars = @ivars ||= @passage.instance_variables_read

    # @return [Array, nil]
    def flags = @flags = defined?(@flags) ? @flags : @passage.flags

    # @return [PartialLocals]
    def locals = @locals ||= @passage.partial_locals

    # @return [Array]
    def local_flags = locals.flags

    # @return [Array<String>]
    def used_param_methods
      @used_param_methods ||= if facts
                                facts.params.filter_map { |r| r['via'] }
                              else
                                @passage.permitted_attributes.map(&:method_name)
                              end
    end

    # @return [Array<Array(String, String)>] +[key_name, model_name]+ pairs for used permitted params
    def param_flags
      @param_flags ||= active_permitted_attributes.flat_map do |pa|
        pa.mismatches.map { |key| [key.name, pa.model_name] }
      end
    end

    # @return [Hash{String => PermittedAttributes}]
    def param_owners
      @param_owners ||= active_permitted_attributes.flat_map { |pa| pa.mismatches.map { |key| [key.name, pa] } }.to_h
    end

    # @return [Array<Array(Array<String>, String)>]
    def unverified_keys
      @unverified_keys ||= @passage.permitted_attributes.select { |pa| pa.model && pa.unverified.any? }
                                   .map { |pa| [pa.unverified.map(&:name), pa.model_name] }
    end

    # @return [Boolean]
    def writers_known? = @passage.permitted_attributes.any?(&:writers_published?)

    # @return [Integer]
    def extra_flags_count = param_flags.size + local_flags.size

    # @return [Integer]
    def warning_count = Array(flags).size + extra_flags_count

    # @return [Hash, nil]
    def flow_gap
      return @flow_gap if defined?(@flow_gap)

      entry_point = "#{@identifier}##{@passage.action}"
      @flow_gap = @repository.flow_failures.find { |f| f['entry_point'] == entry_point }
    end

    # @return [Array<Array(String, String, Integer, String)>] +[origin, label, count, what]+
    def hidden_origin_rows
      HIDDEN_ORIGINS.filter_map do |origin, (label, what)|
        count = @passage.hidden_filter_counts[origin]
        [origin, label, count, what] if count
      end
    end

    # @return [Boolean]
    def filter_matrix_shown? = !@passage.mailer? && @passage.filters.any?

    # @return [Boolean]
    def multiple_conditional_filters? = resolved? && applying.count(&:conditional?) >= 2

    # @return [Integer] count of advisory limit bullets shown in the rail
    def limits_count
      3 + (writers_known? ? 0 : 1) + (locals.published? ? 0 : 1)
    end

    # @param filter [PassageFilter]
    # @param moved_members [Object, nil]
    # @return [Symbol, nil]
    def filter_change(filter, moved_members)
      moved_members&.callback(filter.since_entry, filter.owner || @identifier)
    end

    # @return [DynamicView, nil]
    def dynamic_view
      return @dynamic_view if defined?(@dynamic_view)

      @dynamic_view = @passage.mailer? ? nil : WoodsMap::DynamicView.new(@repository)
    end

    # @return [Boolean]
    def dynamic_attributed? = dynamic_view&.attributed? == true

    # @return [String, nil]
    def dynamic_text
      return nil unless dynamic_attributed?

      @dynamic_text ||= begin
        steps = @ladder_linked ? @ladder.steps(@ladder_event) : []
        dynamic_view.passage(@passage, @ladder_linked && @ladder_model, steps, @ladder_linked && @ladder_event)
      end
    end

    # @return [String, nil]
    def dynamic_refusal = dynamic_text && WoodsMap::DynamicView.refusal(dynamic_text)

    private

    def active_permitted_attributes
      @active_permitted_attributes ||= @passage.permitted_attributes.select do |pa|
        used_param_methods.include?(pa.method_name)
      end
    end
  end
end
