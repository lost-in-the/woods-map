# frozen_string_literal: true

module WoodsMap
  # Model callbacks in the order Rails runs them for one event (create,
  # update, destroy), from the resolved chain the extractor published. Each
  # step keeps its side effects, conditions and the concern it came from.
  #
  # A step is a callback whose method the unit's source or an inlined concern
  # defines, as Woods' own builder draws it (woods#826), so the sequence and
  # the steps table number alike. What is not drawn is counted: by the
  # `origin` Woods publishes on each callback (woods#936) when the generation
  # has it, else as the framework's, inferred from the method not being
  # defined here.
  class Lifecycle
    EVENTS = %w[create update destroy].freeze

    # Sequence budget (R-4), participants plus messages: above it the panel
    # names the budget and keeps the text.
    SEQUENCE_BUDGET = 150

    # The renderings of one chain, in the order the view control offers them
    # (B6-Lifecycle): the sequence first, then the branching flowchart, the
    # lanes, and the C4 dynamic view (B-23), which needs container
    # attribution (W-9) and is offered only when the generation has it.
    VIEWS = %w[sequence flowchart lanes dynamic].freeze

    # Views drawn as a flowchart, held to {FLOWCHART_BUDGET} in nodes.
    NODE_VIEWS = %w[flowchart lanes dynamic].freeze

    # Flowchart and lanes budget (R-4), nodes: the same as the neighbourhood.
    FLOWCHART_BUDGET = 150

    # Chain order per event: the callback types that fire, in sequence.
    ORDER = {
      'create' => %w[before_validation after_validation before_save around_save before_create around_create
                     after_create after_save after_commit after_create_commit after_save_commit after_rollback],
      'update' => %w[before_validation after_validation before_save around_save before_update around_update
                     after_update after_save after_commit after_update_commit after_save_commit after_rollback],
      'destroy' => %w[before_destroy around_destroy after_destroy after_commit after_destroy_commit after_rollback]
    }.freeze

    # Callbacks never drawn as steps: Rails' internal methods and every proc.
    # A proc is labelled by its source site, root-relative for the
    # application (`#<Proc app/models/post.rb:12>`) and gem-relative
    # otherwise (`#<lambda activerecord-7.1.6/lib/active_record/...:93>`),
    # never an absolute path (woods#936). Without a published `origin` they
    # are left out of the count as well ({LifecycleCallbacks}).
    INTERNAL = /\A(_|autosave_associated_records_for_|#<)/

    DEFINITION = /^\s*def\s+(?:self\.)?([a-z_]\w*[?!=]?)/

    # Side-effect key => the verb the step reads with.
    EFFECT_VERBS = { 'columns_written' => 'writes', 'jobs_enqueued' => 'enqueues', 'mailers_triggered' => 'mails',
                     'services_called' => 'calls', 'database_reads' => 'reads' }.freeze

    # One step of a chain.
    Step = Struct.new(:n, :type, :filter, :conditions, :side_effects, :owner, :changed, keyword_init: true) do
      # @return [Array<String>] "writes x", "enqueues Y" phrases
      def effects
        EFFECT_VERBS.filter_map do |key, verb|
          values = Array((side_effects || {})[key])
          "#{verb} #{values.join(', ')}" if values.any?
        end
      end

      # @return [Boolean] whether the step leaves the transaction (a commit callback)
      def commit? = type.to_s.include?('commit')

      # @return [Boolean] whether the step runs only when the transaction rolls back
      def rollback? = type.to_s.include?('rollback')

      # @return [Boolean] whether the step runs inside the database transaction before commit/rollback
      def transaction? = !commit? && !rollback?

      # @return [Boolean] whether it enqueues work that runs in another process
      def async?
        (side_effects || {}).fetch('jobs_enqueued', []).any? || (side_effects || {}).fetch('mailers_triggered', []).any?
      end

      # @return [String, nil] where an async step's work runs: the first job, else the first mailer
      def async_target
        return nil unless async?

        Array(side_effects['jobs_enqueued']).first || Array(side_effects['mailers_triggered']).first || 'Mailer'
      end

      # @return [String] the lane the step runs in: validation, transaction, commit or rollback
      def phase
        return 'validation' if type.to_s.include?('validation')
        return 'commit' if commit?
        return 'rollback' if rollback?

        'transaction'
      end

      # @return [Array<String>] every job and mailer the step hands work to, jobs first
      def async_targets
        Array((side_effects || {})['jobs_enqueued']) + Array((side_effects || {})['mailers_triggered'])
      end

      # @return [String] the condition column, "—" when unconditional
      def condition
        return '—' if conditions.blank?

        conditions.map { |key, value| "#{key}: #{Array(value).join(', ')}" }.join(', ')
      end
    end

    # @param unit [Hash] a model unit
    # @param concern_methods [Hash{String => Array<String>}] concern name => method names it defines
    # @param dynamic [DynamicView, nil] the C4 dynamic renderer; without one, or without
    #   container attribution, the view is not offered
    # @param changed [Since::Changed, nil] with `?since=`, what moved in the
    #   unit's source: a step is marked when its method or declaration did
    # @param repository [Repository, nil] when given, the sequence comes from Woods' builder (woods#826)
    def initialize(unit, concern_methods: {}, dynamic: nil, changed: nil, repository: nil)
      @unit = unit
      @repository = repository
      @changed = changed
      @dynamic = dynamic
      @concern_methods = concern_methods
      @split = LifecycleCallbacks.new(unit, concern_methods)
      @owner = unit['identifier']
    end

    # @!method callbacks
    #   @return (see LifecycleCallbacks#callbacks)
    # @!method hidden
    #   @return (see LifecycleCallbacks#hidden)
    # @!method origin?
    #   @return (see LifecycleCallbacks#origin?)
    # @!method framework
    #   @return (see LifecycleCallbacks#framework)
    # @!method drawn_elsewhere
    #   @return (see LifecycleCallbacks#drawn_elsewhere)
    delegate :callbacks, :hidden, :origin?, :framework, :drawn_elsewhere, to: :@split

    # The chain for one event, numbered from 1.
    #
    # @param event [String] create, update or destroy
    # @return [Array<Step>]
    def steps(event)
      ORDER.fetch(event, []).flat_map { |type| callbacks.select { |cb| fires?(cb, type, event) } }
           .each_with_index.map { |cb, index| step(cb, index + 1) }
    end

    # One association delete cascade declared with `dependent:` on the model.
    Cascade = Struct.new(:macro, :name, :target, :dependent, keyword_init: true)

    # @return [Array<Cascade>] associations that run a delete/nullify/restrict action on destroy
    def destroy_cascades
      Array(@unit.dig('metadata', 'associations')).filter_map do |assoc|
        dep = assoc.dig('options', 'dependent').to_s.presence
        next unless dep

        Cascade.new(macro: assoc['type'].to_s, name: assoc['name'].to_s, target: assoc['target'].to_s, dependent: dep)
      end
    end

    # @return [Hash{String => Array<Step>}] event => steps, events with none left out
    def chains
      EVENTS.index_with { |event| steps(event) }.reject { |_, steps| steps.empty? }
    end

    # Mermaid sequence text for one event: the app calls each step on the
    # model; an async step hands off to its job or mailer. The numbers match
    # the steps table (`autonumber`). Participants are aliased so namespaced
    # names (`Admin::User`) stay valid Mermaid.
    #
    # Woods' own builder draws it when the loaded Woods has one (woods#826).
    #
    # @param event [String] create, update or destroy
    # @return [String]
    def mermaid(event)
      WoodsDiagrams.lifecycle(@repository, @owner, event) || local_mermaid(event)
    end

    # The map's own sequence text, for a Woods without the diagram builders.
    #
    # @param event [String] create, update or destroy
    # @return [String]
    def local_mermaid(event)
      list = steps(event)
      targets = list.filter_map(&:async_target).uniq
      lines = ['sequenceDiagram', '  autonumber', '  participant App', "  participant M as #{@owner}"]
      targets.each_with_index { |target, i| lines << "  participant A#{i} as #{target}" }
      list.each do |s|
        lines << (s.async? ? "  M-)A#{targets.index(s.async_target)}: #{s.filter}" : "  App->>M: #{s.type} #{s.filter}")
      end
      lines.join("\n")
    end

    # @return [String]
    def flowchart(event) = chart(event).flowchart

    # @return [String]
    def lanes(event) = chart(event).lanes

    # @return [Array<String>] the views this chain offers: {VIEWS}, the dynamic one only with containers
    def views = @dynamic&.attributed? ? VIEWS : VIEWS - %w[dynamic]

    # @return [String]
    def dynamic(event) = @dynamic.lifecycle(@unit, steps(event), event)

    # The text for one view of one event.
    #
    # @param view [String] one of {VIEWS}
    # @param event [String] create, update or destroy
    # @return [String]
    def diagram(view, event)
      case view
      when 'flowchart' then flowchart(event)
      when 'lanes' then lanes(event)
      when 'dynamic' then dynamic(event)
      else mermaid(event)
      end
    end

    # @param view [String] one of {VIEWS}
    # @param event [String]
    # @return [Integer] what the view's budget counts: participants plus
    #   messages for the sequence, nodes for the flowchart and the lanes
    def size(view, event)
      case view
      when 'flowchart' then chart(event).flowchart_size
      when 'lanes' then chart(event).lanes_size
      when 'dynamic' then DynamicView.size(dynamic(event))
      else sequence_size(event)
      end
    end

    # @param view [String] one of {VIEWS}
    # @return [Integer] the budget (R-4) that view is held to
    def budget(view)
      NODE_VIEWS.include?(view) ? FLOWCHART_BUDGET : SEQUENCE_BUDGET
    end

    # @param event [String] create, update or destroy
    # @return [Integer] participants plus messages in the event's sequence
    def sequence_size(event)
      list = steps(event)
      2 + list.filter_map(&:async_target).uniq.size + list.size
    end

    # @param event [String] create, update or destroy
    # @param view [String] one of {VIEWS}; the sequence by default
    # @return [Boolean] whether the event's view would exceed its budget
    def over_budget?(event, view: 'sequence')
      size(view, event) > budget(view)
    end

    # @param event [String] create, update or destroy
    # @param view [String] one of {VIEWS}; the sequence by default
    # @return [String, nil] why the view is not drawn, nil within its budget
    def refusal(event, view: 'sequence')
      return nil unless over_budget?(event, view: view)

      sequence = NODE_VIEWS.exclude?(view)
      "#{size(view, event)} #{sequence ? 'participants and messages' : 'nodes'} is over the " \
        "#{sequence ? 'sequence' : 'flowchart'} budget of #{budget(view)}"
    end

    private

    def chart(event)
      LifecycleChart.new(steps(event), "#{@owner} #{event}")
    end

    def fires?(callback, type, event)
      return false unless callback['type'].to_s == type

      on = Array(callback.dig('conditions', 'on')).map(&:to_s)
      on.empty? || on.include?(event)
    end

    def step(callback, number)
      owner = owner_of(callback['filter'].to_s)
      Step.new(n: number, type: callback['type'].to_s, filter: callback['filter'].to_s,
               conditions: (callback['conditions'] || {}).except('on'), side_effects: callback['side_effects'],
               owner: owner, changed: @changed&.callback(callback, owner))
    end

    def owner_of(method_name)
      @concern_methods.find { |_, methods| methods.include?(method_name) }&.first || @owner
    end
  end
end
