# frozen_string_literal: true

module Api
  module Presenters
    # A page of venue photos, oldest first.
    class VenuePhotosPresenter < Page
      items VenuePhotoPresenter, as: :photos
    end
  end
end
