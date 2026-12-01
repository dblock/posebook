# frozen_string_literal: true

module Api
  module Presenters
    # A participant's membership in a program the token's user manages. Contact details are on the linked person.
    class ParticipantPresenter < Base
      represents ProgramMembership, exclude: {
        program_id: 'The program is in the path and the program link.',
        roles: 'Always includes participant; coordinators are not listed.'
      }

      field :user_id, 'Person ID.'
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

      link(:self) { |opts| api_url(opts, "/programs/#{represented.program_id}/participants/#{represented.id}") }
      link(:person) { |opts| api_url(opts, "/people/#{represented.user_id}") }
      link(:program) { |opts| api_url(opts, "/programs/#{represented.program_id}") }
      link(:alternate) do |opts|
        web_link(opts, "/programs/#{represented.program_id}/participants/#{represented.id}/edit")
      end
    end
  end
end
