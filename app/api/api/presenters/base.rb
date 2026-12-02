# frozen_string_literal: true

module Api
  module Presenters
    # Base HAL decorator. Resource presenters declare the model they represent and list every exposed field
    # explicitly; Api::Coverage fails the suite until each stored field is either exposed or excluded with a reason.
    class Base < Grape::Roar::Decorator
      include Roar::JSON::HAL
      include Roar::Hypermedia

      # Fields no resource exposes, with the reason.
      SHARED_EXCLUSIONS = {
        '_slugs' => 'Slug history; the current slug is exposed as slug.',
        'custom_slug' => 'Slug override; the current slug is exposed as slug.',
        'lock_version' => 'Optimistic locking counter.',
        'modifier_id' => 'Audit history author.',
        'version' => 'Audit history version.'
      }.freeze

      # Top-level constants: inside a decorator, Object and Hash resolve to Representable modules.
      SWAGGER_TYPES = {
        ::Array => 'string', ::BigDecimal => 'string', ::BSON::ObjectId => 'string', ::Date => 'date',
        ::Float => 'number', ::Hash => 'object', ::Integer => 'integer', ::Mongoid::Boolean => 'boolean',
        ::Object => 'string', ::String => 'string', ::Symbol => 'string', ::Time => 'dateTime'
      }.freeze

      class << self
        attr_reader :model, :exclusions

        # Declares the represented model, its resource-specific exclusions, and the id property.
        def represents(model, exclude: {})
          @model = model
          @exclusions = SHARED_EXCLUSIONS.merge(exclude.transform_keys(&:to_s))
          field :_id, "#{model.model_name.human} ID.", as: :id
        end

        # Exposes a stored field, or a computed method with `type:`, with its OpenAPI type inferred from the model.
        # `from:` reads a stored field through a method, or a lambda taking the record, that filters it or fills in a
        # default; a nil result leaves the field out.
        def field(name, desc, as: name, type: nil, from: name)
          stored = model.fields[name.to_s]
          type ||= stored&.type || raise(ArgumentError, "#{model}.#{name} is not a field; pass type:.")
          read = from.to_proc
          property as, getter: ->(represented:, **) { Base.serialize(read.call(represented)) },
                       field: name.to_s,
                       documentation: { type: SWAGGER_TYPES.fetch(type), is_array: type == ::Array, desc: }
        end

        # Stored field names exposed by this presenter.
        def exposed_fields = definitions.values.filter_map { it[:field] }

        def serialize(value)
          case value
          when BSON::ObjectId then value.to_s
          when BigDecimal then value.to_s('F')
          when ::Array then value.map { serialize(it) }
          else value
          end
        end
      end

      private

      def api_url(opts, path, **query) = Links.api(opts[:env], path, **query)

      def web_link(opts, path) = { href: Links.web(opts[:env], path), type: 'text/html' }
    end
  end
end
