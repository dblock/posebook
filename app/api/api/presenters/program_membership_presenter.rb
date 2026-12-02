# frozen_string_literal: true

module Api
  module Presenters
    # A user's membership in a program the token's user manages, as a participant, a coordinator, or both. Contact
    # details are on the linked user; the participant fields keep their defaults on a coordinator-only membership.
    class ProgramMembershipPresenter < Base
      represents ProgramMembership, exclude: {
        program_id: 'The program is in the path and the program link.'
      }

      field :user_id, 'User ID.'
      field :roles, 'Roles in the program: participant, program_coordinator, or both.'
      field :display_name_override, 'Display name in this program, if it differs from the public name.'
      field :participant_paused, 'Whether booking is paused.'
      field :participant_pause_reason, 'Why booking is paused, if it is.'
      field :notes, 'Coordinator notes, private to the program.'
      field :instagram_hidden, 'Whether the Instagram handle is hidden in this program.'
      field :photos_hidden, 'Whether photos are hidden in this program.'
      field :booking_invited_at, 'When the participant was last invited to book, if ever.'
      field :booking_invited_by_id, 'User ID of whoever sent the last booking invitation, if any.'
      field :created_at, 'Joined.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, "/programs/#{represented.program_id}/memberships/#{represented.id}") }
      link(:user) { |opts| api_url(opts, "/users/#{represented.user_id}") }
      link(:program) { |opts| api_url(opts, "/programs/#{represented.program_id}") }
      link(:alternate) { |opts| web_link(opts, web_path) }

      private

      # Participants are edited on the web; coordinators are listed with the program's other coordinators.
      def web_path
        program = "/programs/#{represented.program_id}"
        return "#{program}/coordinators" unless represented.roles.include?('participant')

        "#{program}/participants/#{represented.id}/edit"
      end
    end
  end
end
