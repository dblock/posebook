# frozen_string_literal: true

module Api
  module Presenters
    # A page of program photos, oldest first.
    class ProgramPhotosPresenter < Page
      items ProgramPhotoPresenter, as: :photos
    end
  end
end
