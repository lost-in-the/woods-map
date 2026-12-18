# frozen_string_literal: true

module WoodsMap
  # A static callback chain retaining published guards and transaction phases.
  # Callback ownership is not evidence of the process or caller executing it.
  class LifecycleSequence
    # @param steps [Array<Lifecycle::Step>] numbered callbacks
    # @param owner [String] the model receiving the callbacks
    def initialize(steps, owner)
      @steps = steps
      @owner = owner
      @targets = steps.flat_map(&:async_targets).uniq
    end

    # @return [String] Mermaid sequence text, not an observed execution trace
    def mermaid
      lines = ['sequenceDiagram']
      lines << '  autonumber' if @targets.empty?
      lines.push('  participant App', "  participant M as #{safe(@owner)}")
      @targets.each_with_index { |target, i| lines << "  participant A#{i} as #{safe(target)}" }
      @steps.chunk(&:phase).each do |phase, steps|
        boundary = { 'commit' => 'transaction commits', 'rollback' => 'transaction rolls back' }[phase]
        lines << "  opt #{boundary}" if boundary
        steps.each { |step| lines.concat(messages(step)) }
        lines << '  end' if boundary
      end
      lines.join("\n")
    end

    # @return [Integer] participants plus callback and hand-off messages
    def size
      2 + @targets.size + @steps.size + @steps.sum { |step| step.async_targets.uniq.size }
    end

    private

    def messages(step)
      lines = []
      lines << "  opt #{safe(step.condition)}" if step.conditions.present?
      number = @targets.empty? ? '' : "#{step.n} · "
      lines << "  App->>M: #{number}#{safe("#{step.type} #{step.filter}")}"
      lines.concat(async_messages(step))
      lines << '  end' if step.conditions.present?
      lines
    end

    def async_messages(step)
      jobs = Array((step.side_effects || {})['jobs_enqueued'])
      step.async_targets.uniq.map do |target|
        verb = jobs.include?(target) ? 'enqueues' : 'mails'
        "  M-)A#{@targets.index(target)}: #{verb} #{safe(target)}"
      end
    end

    def safe(text)
      text.to_s.tr("\r\n;#", '  ,,')
    end
  end
end
