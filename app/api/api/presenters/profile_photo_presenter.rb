# frozen_string_literal: true

module Api
  module Presenters
    # A person's profile photo: all of them for managers of programs they participate in, or applied to and shared their
    # profile with; public ones otherwise, as in the web gallery.
    class ProfilePhotoPresenter < PhotoPresenter
      photo ProfilePhoto, owner: :person

      private

      def owner_path = "/people/#{represented.user.id}"
      def api_path = "#{owner_path}/photos/#{represented.id}"
      def web_path = "/participants/#{represented.user.id}/photos/#{represented.id}"
    end
  end
end
