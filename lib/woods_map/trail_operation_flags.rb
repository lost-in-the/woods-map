# frozen_string_literal: true

module WoodsMap
  # Trail flags backed by published flow operations, including nested branches.
  module TrailOperationFlags
    private

    def operation_flags(step)
      flags = []
      each_operation(step.operations) do |operation|
        flags << ambiguous_flag(step, operation) if operation.key?(:ambiguous_candidates)
        case operation[:type]&.to_sym
        when :conditional
          if operation[:kind].to_s == 'if' && Array(operation[:else_ops]).empty?
            flags << flag(step.identity, :no_else, "if #{operation[:condition]} has no else operations",
                          'flow conditional', operation)
          end
        when :dynamic_dispatch
          text = "#{operation[:target]}.#{operation[:method]}: the target is not resolved"
          flags << flag(step.identity, :dynamic, text,
                        'flow dynamic_dispatch', operation)
        end
      end
      flags
    end

    def ambiguous_flag(step, operation)
      found = flag(step.identity, :ambiguous, "? ambiguous call in #{step.title} .#{operation[:method]}",
                   'flow ambiguous_candidates', operation)
      found.candidates = Array(operation[:ambiguous_candidates])
      found
    end

    def callback_flags(step)
      step.operations.filter_map do |op|
        conditions = (op[:conditions] || {}).transform_keys(&:to_s).slice('if', 'unless')
        next if conditions.empty? || op[:unexpanded]

        text = conditions.map { |key, values| "#{key} #{Array(values).join(', ')}" }.join('; ')
        flag([step.unit, 'model'], :conditional_callback, "#{op[:callback]} #{op[:method]} runs only #{text}",
             'conditions on the published callback')
      end
    end

    def transaction_enqueue_flags(identity, unit)
      Array(unit.dig('metadata', 'callbacks')).filter_map do |cb|
        next unless cb.is_a?(Hash)

        cb_type = cb['type'].to_s
        next if cb_type.empty? || cb_type.include?('commit') || cb_type.include?('rollback')

        effects = cb['side_effects']
        next unless effects.is_a?(Hash)

        async = Array(effects['jobs_enqueued']) + Array(effects['mailers_triggered'])
        next if async.empty?

        flag(identity, :tx_enqueue,
             "#{cb_type} #{cb['filter']} enqueues #{async.uniq.join(', ')} inside the DB transaction — " \
             'worker may run before commit or after rollback; prefer after_commit.',
             'callback side effects (runtime)')
      end
    end
  end
end
