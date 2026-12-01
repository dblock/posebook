# frozen_string_literal: true

module Api
  module Presenters
    # A page of profile photos, oldest first.
    class ProfilePhotosPresenter < Page
      items ProfilePhotoPresenter, as: :photos
    end
  end
end
