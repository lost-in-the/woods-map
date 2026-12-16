# frozen_string_literal: true

module WoodsMap
  # The units index: every typed identity of the generation, grouped by type.
  # The overview shows the first rows of each type with their exact counts;
  # `?type=` lists one type a page at a time, so no page carries every unit.
  class UnitsIndex
    # Rows each type shows on the overview; the type's own page lists the rest.
    PER_TYPE = 15
    # Rows on one page of a type's own listing.
    PER_PAGE = 500

    # Primary Rails application-code types in developer priority order.
    APP_TYPES = %w[model controller service job scheduled_job mailer concern view_template component
                   view_component helper policy pundit_policy serializer action_cable_channel graphql_type
                   graphql_operation event state_machine lib poro].freeze
    # Data layer, frontend modules, routing, and framework boundary types.
    DATA_ROUTING_TYPES = %w[database_table database_view migration route route_file js_module middleware engine].freeze
    # Config, tests, docs, and extractor meta types.
    META_TYPES = %w[configuration config_file i18n rake_task test_mapping factory test_support doc caching
                    package rails_source gem_source external_consumer].freeze

    # @return [Hash{String => Integer}] type => units of that type, ordered by developer priority
    attr_reader :type_counts
    # @return [String, nil] the one type listed, when ?type= names a present type
    attr_reader :type
    # @return [String, nil] original requested filter, distinct from the resolved type
    attr_reader :requested_type
    # @return [ListPage, nil] that type's page
    attr_reader :list

    # @param listing [Hash{String => Array<Hash>}] {Repository#unit_listing}
    # @param type [Object] the requested type
    # @param page [Object] the requested page
    def initialize(listing, type: nil, page: nil)
      @listing = listing.transform_values { |units| sort_app_first(units) }
      @type_counts = ordered_type_counts(@listing)
      @requested_type = type if type.is_a?(String)
      @type = resolve_type(@listing, type)
      @list = ListPage.new(@listing[@type], page, per: PER_PAGE) if @type
    end

    # @return [Boolean] whether a nonblank requested type is unavailable in this generation
    def unavailable_type? = @requested_type.present? && @type.nil?

    # @return [Integer] every unit of the generation
    def unit_count
      @type_counts.values.sum
    end

    # Types grouped into Application code, Data, frontend & routing, and
    # Config, tests & meta for the Units sidebar rail. Empty sections are omitted.
    #
    # @return [Array<Array(String, Array<Array(String, Integer)>)>]
    def type_sections
      buckets = { 'Application code' => [], 'Data, frontend & routing' => [], 'Config, tests & meta' => [] }
      @type_counts.each do |key, count|
        buckets[section_for(key)] << [key, count]
      end
      buckets.reject { |_, entries| entries.empty? }.to_a
    end

    # @return [Hash{String => Array<Hash>}] type => the rows this page shows
    def groups
      return { @type => @list.items } if @type

      @type_counts.each_key.with_object({}) do |key, result|
        result[key] = @listing[key].first(PER_TYPE)
      end
    end

    private

    def sort_app_first(units)
      units.sort_by do |u|
        path = u['file_path'].to_s
        [path.start_with?('/') ? 1 : 0, u['identifier'].to_s.downcase]
      end
    end

    def ordered_type_counts(listing)
      counts = listing.transform_values(&:size)
      counts.sort_by { |key, _| sort_key(key) }.to_h
    end

    def section_for(key)
      return 'Data, frontend & routing' if DATA_ROUTING_TYPES.include?(key)
      return 'Config, tests & meta' if META_TYPES.include?(key)

      'Application code'
    end

    def sort_key(key)
      if (idx = APP_TYPES.index(key))
        [0, idx, '']
      elsif (idx = DATA_ROUTING_TYPES.index(key))
        [1, idx, '']
      elsif META_TYPES.include?(key)
        [2, 0, display_name(key)]
      else
        [0, APP_TYPES.size, display_name(key)]
      end
    end

    def display_name(key)
      (defined?(CopyHelper) ? CopyHelper.type_label(key, count: 2) : key.tr('_', ' ')).downcase
    end

    def resolve_type(listing, requested)
      return nil unless requested.is_a?(String) && !requested.empty?
      return requested if listing.key?(requested)

      listing.keys.find { |key| key.pluralize == requested }
    end
  end
end
