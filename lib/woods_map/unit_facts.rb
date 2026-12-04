# frozen_string_literal: true

module WoodsMap
  # Type-specific rows from the selected unit's published metadata only.
  # Missing facts stay unknown; an explicitly empty list is not an absent list.
  class UnitFacts
    FIELDS = {
      'job' => ['Job', [
        ['kind', 'job_type'], ['queue', 'queue'], ['perform params', 'perform_params', :parameters],
        ['scheduled', 'scheduled'], ['retry on', 'retry_on', :list], ['discard on', 'discard_on', :list],
        ['enqueued jobs', 'enqueues_jobs', :list]
      ]],
      'mailer' => ['Mailer', [
        ['actions', 'actions', :list], %w[delivery delivery_method], %w[layout layout],
        ['templates', 'templates', :templates], ['helpers', 'helpers', :list], ['callbacks', 'callbacks', :count]
      ]],
      'view_template' => ['Template', [
        ['engine', 'template_engine'], ['partial', 'is_partial'], ['@variables', 'instance_variables', :list],
        ['helpers', 'helpers_called', :list], ['partials', 'partials_rendered', :list]
      ]],
      'concern' => ['Concern', [
        ['kind', 'concern_type'], ['scope', 'concern_scope'], ['ActiveSupport', 'uses_active_support'],
        ['instance methods', 'instance_methods', :list], ['class methods', 'class_methods', :list],
        ['callbacks', 'callbacks_defined', :count], ['scopes', 'scopes_defined', :count]
      ]],
      'serializer' => ['Serializer', [
        %w[kind serializer_type], %w[model wrapped_model], ['attributes', 'attributes', :list],
        ['associations', 'associations', :count], ['views', 'views', :list], ['methods', 'custom_methods', :list]
      ]],
      'database_table' => ['Table', [
        ['name', 'table_name'], ['database', 'database'], ['primary key', 'primary_key', :primary_key],
        ['columns', 'column_count'], ['indexes', 'indexes', :count], ['foreign keys', 'foreign_keys', :count],
        ['models', 'models', :list]
      ]]
    }.freeze

    NOTES = {
      'job' => [['not counted', 'mail deliveries (deliver_later) are outside the enqueued jobs list']]
    }.freeze

    # @param unit [Hash] a typed unit from the pinned generation
    def initialize(unit)
      @type = unit['type']
      @metadata = unit['metadata'] || {}
    end

    # @param parameter [Hash] a published parameter record (name, splat, has_default)
    # @return [String] its name, a splat prefix and an optional marker, never a default value
    def self.parameter_label(parameter)
      prefix = { 'single' => '*', 'double' => '**' }[parameter['splat']]
      "#{prefix}#{parameter['name']}#{' (optional)' if parameter['has_default']}"
    end

    # Concise one-line preview of a structural fact tile for collapsed headers.
    #
    # @param tile [Hash, nil] a tile with :eyebrow and :rows
    # @return [String, nil]
    def self.summary_for(tile)
      return nil unless tile && tile[:rows].is_a?(Array)

      parts = tile[:rows].filter_map { |label, raw| summary_item(label, raw) }
      parts.first(3).join(' · ').presence
    end

    def self.summary_item(label, raw)
      return nil if ['source', 'not counted'].include?(label)

      text = summary_text(raw)
      return nil if text.blank? || ['not recorded', 'none recorded', 'none', 'no'].include?(text)
      return label if text == 'yes'

      if text.include?(', ') && text.length > 26
        count = text.split(', ').size
        "#{count} #{label}"
      else
        "#{label}: #{text}"
      end
    end

    def self.summary_text(raw)
      case raw
      when Hash then raw[:link]&.last.to_s
      when String, Numeric then raw.to_s.strip
      end
    end
    private_class_method :summary_item, :summary_text

    # @return [Hash, nil] a facts tile, or nil for types with existing generic tiles
    def tile
      title, fields = FIELDS[@type]
      return nil unless fields

      rows = fields.map do |label, key, format|
        raw = @metadata[key]
        raw = @metadata['columns'].size if raw.nil? && key == 'column_count' && @metadata['columns'].is_a?(Array)
        [label, value(raw, format)]
      end
      { eyebrow: title, rows: rows + NOTES.fetch(@type, []) + [['source', { layer: 'published unit metadata' }]] }
    end

    private

    def value(raw, format)
      return 'not recorded' if raw.nil?

      case format
      when :list then list(raw)
      when :count then raw.is_a?(Array) ? raw.size.to_s : 'not recorded'
      when :templates then template_count(raw)
      when :parameters then parameters(raw)
      when :primary_key then raw.is_a?(Array) ? list(raw) : scalar(raw)
      else scalar(raw)
      end
    end

    def list(raw)
      return 'not recorded' unless raw.is_a?(Array) && raw.all? { |v| v.is_a?(String) || v.is_a?(Numeric) }

      raw.empty? ? 'none recorded' : raw.join(', ')
    end

    def parameters(raw)
      return 'not recorded' unless raw.is_a?(Array) && raw.all? { |v| v.is_a?(Hash) && v['name'].is_a?(String) }
      return 'none recorded' if raw.empty?

      raw.map { |parameter| self.class.parameter_label(parameter) }.join(', ')
    end

    def template_count(raw)
      return 'not recorded' unless raw.is_a?(Hash) && raw.values.all?(Array)

      raw.values.sum(&:size).to_s
    end

    def scalar(raw)
      case raw
      when true then 'yes'
      when false then 'no'
      when String, Numeric then raw.to_s.presence || 'not recorded'
      else 'not recorded'
      end
    end
  end
end
