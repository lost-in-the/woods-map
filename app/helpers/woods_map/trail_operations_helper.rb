# frozen_string_literal: true

module WoodsMap
  # Plain operation trees shared by Request flow, Lifecycle and Trail.
  module TrailOperationsHelper
    # Operation kinds as the steps table reads them.
    OPERATION_WORDS = { 'async' => 'enqueues', 'callback' => 'callback', 'call' => 'calls', 'conditional' => 'if',
                        'dynamic_dispatch' => 'dispatches', 'transaction' => 'transaction',
                        'response' => 'responds' }.freeze

    # @param operation [Hash] a flow operation
    # @return [ActiveSupport::SafeBuffer, String] one line: kind, target and method
    def trail_operation_text(operation, file: nil)
      children = trail_operation_children(operation, operation[:file] || file)
      safe_join([trail_operation_label(operation), *children], tag.br)
    end

    def trail_operation_label(operation)
      if operation.key?(:ambiguous_candidates)
        return safe_join(["? ambiguous call .#{operation[:method]}: ",
                          flow_candidates(operation[:ambiguous_candidates])])
      end

      case operation[:type].to_s
      when 'callback'
        suffix = operation[:unexpanded] ? " (#{operation[:unexpanded]})" : ''
        "#{operation[:callback]} #{operation[:method]}#{suffix}"
      when 'conditional' then "#{operation[:kind] || 'if'} #{operation[:condition]}"
      when 'transaction' then safe_join(['transaction on ', unit_link(operation[:receiver].to_s)])
      when 'response' then [operation[:render_method] || 'responds', operation[:status_code]].compact.join(' ')
      else trail_operation_target(operation)
      end
    end

    def trail_operation_children(operation, file)
      %i[nested then_ops else_ops].flat_map do |key|
        Array(operation[key]).reject { |child| child[:unexpanded] }.map do |child|
          branch = { then_ops: 'then: ', else_ops: 'else: ' }.fetch(key, '')
          child_file = child[:file] || file
          line = child[:line] && code_line_link(child_file, child[:line])
          row = safe_join([branch, trail_operation_label(child), (' at ' if line), line].compact)
          safe_join([row, *trail_operation_children(child, child_file)], tag.br)
        end
      end
    end

    # Keep missing response evidence separate from action facts or model selection.
    # @param operations [Array<Hash>]
    # @return [Boolean]
    def trail_response_recorded?(operations)
      Array(operations).any? do |op|
        next false if op[:unexpanded]

        op[:type].to_s == 'response' ||
          %i[nested then_ops else_ops].any? { |key| trail_response_recorded?(op[key]) }
      end
    end

    private

    def trail_operation_target(operation)
      word = OPERATION_WORDS.fetch(operation[:type].to_s, operation[:type].to_s)
      label = [operation[:target], operation[:method]].compact.join('.')
      target = if operation[:target].present?
                 method_or_unit_link(operation[:target].to_s, operation[:method], label: label, kind: 'constant')
               else
                 ERB::Util.html_escape(label)
               end
      mailer = operation[:mailer_action] ? " → #{operation[:mailer_action]}" : ''
      safe_join([word, ' ', target, mailer])
    end
  end
end
