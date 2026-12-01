# frozen_string_literal: true

module Api
  module Presenters
    # A photo of a venue: all of them for its coordinators, public ones for managers of its programs.
    class VenuePhotoPresenter < PhotoPresenter
      photo VenuePhoto, owner: :venue, exclude: { venue_id: 'The venue is in the path and the venue link.' }

      private

      def owner_path = "/venues/#{represented.venue_id}"
      def api_path = "#{owner_path}/photos/#{represented.id}"
      def web_path = api_path
    end
  end
end
