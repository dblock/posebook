# frozen_string_literal: true

module Types
  class VenueType < BaseObject
    exposes Venue, exclude: {
      _slugs: 'See slug.', custom_slug: 'See slug.', booking_revision: 'Internal change counter.',
      notification_settings: 'Managed on the web.'
    }

    field :slug, String, null: false
    field :name, String, null: false
    field :active, Boolean, null: false
    field :address, String
    field :google_maps_url, String
    field :instagram_handle, String
    field :description, String, 'Markdown.'
    field :primary_photo_id, ID
  end
end
