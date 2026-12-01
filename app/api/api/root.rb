# frozen_string_literal: true

module Api
  # The JSON API, mounted at /api. Clients request a version with the
  # application/vnd.posebook-v1+json media type and receive HAL (application/hal+json); requests without a version
  # get v1. Additive changes stay in v1; breaking changes get a new version mounted alongside it.
  class Root < Grape::API
    MEDIA_TYPE = 'application/hal+json'

    version 'v1', using: :header, vendor: 'posebook', strict: false, cascade: false
    content_type :json, MEDIA_TYPE
    format :json
    formatter :json, Grape::Formatter::Roar
    default_error_formatter :json

    helpers Api::Authentication

    rescue_from Mongoid::Errors::DocumentNotFound do
      error!({ error: 'Not found.' }, 404)
    end

    rescue_from Grape::Exceptions::InvalidVersionHeader do
      error!({ error: 'This API version is not supported. Request application/vnd.posebook-v1+json.' }, 406)
    end

    rescue_from Grape::Exceptions::ValidationErrors do |e|
      error!({ error: "#{e.full_messages.to_sentence}." }, 400)
    end

    before { authenticate! unless request.path_info.start_with?('/docs') }

    mount Api::Endpoints::RootEndpoint
    mount Api::Endpoints::UserEndpoint
    mount Api::Endpoints::ProgramsEndpoint
    mount Api::Endpoints::VenuesEndpoint
    mount Api::Endpoints::ParticipantsEndpoint
    mount Api::Endpoints::PeopleEndpoint
    mount Api::Endpoints::BookingsEndpoint
    mount Api::Endpoints::PhotosEndpoint

    add_swagger_documentation(
      mount_path: '/docs',
      doc_version: 'v1',
      info: { title: 'Posebook API', description: 'HAL resources for Posebook programs and bookings.' },
      security_definitions: { bearer: { type: 'apiKey', name: 'Authorization', in: 'header' } },
      security: [{ bearer: [] }]
    )

    route :any, '*path' do
      error!({ error: 'Not found.' }, 404)
    end
  end
end
