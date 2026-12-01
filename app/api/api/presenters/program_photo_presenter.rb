# frozen_string_literal: true

module Api
  module Presenters
    # A photo of a program the token's user manages, public or not.
    class ProgramPhotoPresenter < PhotoPresenter
      photo ProgramPhoto, owner: :program, exclude: { program_id: 'The program is in the path and the program link.' }

      private

      def owner_path = "/programs/#{represented.program_id}"
      def api_path = "#{owner_path}/photos/#{represented.id}"
      def web_path = api_path
    end
  end
end
