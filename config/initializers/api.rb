# frozen_string_literal: true

# HAL presenters and OpenAPI generation for the API mounted at /api; see Api::Root.
require 'roar/json/hal'
require 'grape-swagger-representable'

module Api
  # Documents HAL presenters for OpenAPI. Roar's links representer builds each link from a lambda, which the
  # representable parser cannot walk, so `_links` is documented as an object of link relations instead.
  class HalModelParser < GrapeSwagger::Representable::Parser
    private

    def parse_representer_property(property)
      if property[:decorator] == Roar::JSON::HAL::Links::Representer
        return { type: :object, description: 'HAL links by relation.' }
      end

      super
    end
  end
end

GrapeSwagger.model_parsers.insert_before(GrapeSwagger::Representable::Parser, Api::HalModelParser, 'Grape::Roar::Decorator')
