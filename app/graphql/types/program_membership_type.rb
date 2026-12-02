# frozen_string_literal: true

module Types
  # A user's membership in a program you manage, as a participant, a coordinator, or both.
  class ProgramMembershipType < BaseObject
    exposes ProgramMembership, exclude: { program_id: 'Reached through its program.' }

    field :user, UserType, null: false
    field :roles, [String], 'participant, program_coordinator, or both.', null: false
    field :display_name_override, String
    field :participant_paused, Boolean, null: false
    field :participant_pause_reason, String
    field :notes, String, 'Private coordinator notes.'
    field :instagram_hidden, Boolean, null: false
    field :photos_hidden, Boolean, null: false
    field :booking_invited_at, GraphQL::Types::ISO8601DateTime
    field :booking_invited_by_id, ID
  end
end
