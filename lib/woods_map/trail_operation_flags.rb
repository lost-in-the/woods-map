# frozen_string_literal: true

module WoodsMap
  # Trail flags backed by published flow operations, including nested branches.
  module TrailOperationFlags
    private

    def operation_flags(step)
      flags = []
      each_operation(step.operations) do |operation|
        flags << ambiguous_flag(step, operation) if operation.key?(:ambiguous_candidates)
        extra = operation_kind_flag(step, operation)
        flags << extra if extra
      end
      flags
    end

    def operation_kind_flag(step, operation)
      case operation[:type]&.to_sym
      when :conditional
        return unless unguarded_if_without_else?(operation)

        flag(step.identity, :no_else, "if #{operation[:condition]} has no else operations", 'flow conditional',
             operation)
      when :dynamic_dispatch
        flag(step.identity, :dynamic, "#{operation[:target]}.#{operation[:method]}: the target is not resolved",
             'flow dynamic_dispatch', operation)
      end
    end

    def unguarded_if_without_else?(operation)
      operation[:kind].to_s == 'if' && Array(operation[:else_ops]).empty? &&
        !RiskPolicy.params_guard?(operation[:condition])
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
      RiskPolicy.tx_enqueue_callbacks(unit).map do |cb_type, filter, async|
        flag(identity, :tx_enqueue,
             "#{cb_type} #{filter} enqueues #{async.join(', ')} inside the DB transaction — " \
             'worker may run before commit or after rollback; prefer after_commit.',
             'callback side effects (runtime)')
      end
    end
  end
end
