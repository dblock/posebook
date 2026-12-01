# frozen_string_literal: true

module Api
  module Presenters
    # A venue the token's user coordinates or hosts a program the user manages.
    class VenuePresenter < Base
      represents Venue, exclude: {
        booking_revision: 'Internal booking change counter.',
        notification_settings: 'Notification templates and timing; managed on the web.'
      }

      field :slug, 'URL slug.', type: String
      field :name, 'Name.'
      field :active, 'Whether the venue and its programs accept bookings.'
      field :address, 'Street address.'
      field :google_maps_url, 'Google Maps link, if set.'
      field :instagram_handle, 'Instagram handle, if any.'
      field :description, 'Public description, Markdown.'
      field :primary_photo_id, 'Primary photo ID, if any.'
      field :created_at, 'Created.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, "/venues/#{represented.id}") }
      link(:photos) { |opts| api_url(opts, "/venues/#{represented.id}/photos") }
      link(:alternate) { |opts| web_link(opts, "/venues/#{represented.slug}") }
    end
  end
end
