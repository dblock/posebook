# frozen_string_literal: true

module Types
  class BookingType < BaseObject
    exposes Booking, exclude: {
      program_id: 'Reached through its program.', time_changes: 'Rescheduling history; on the web.',
      attendance_changes: 'Attendance history; on the web.', lock_version: 'Web form revision.'
    }

    field :user, UserType, null: false
    field :status, String, 'confirmed, canceled, or rescheduled.', null: false
    field :display_status, String, 'As shown on the web, such as Booked or Completed.', null: false
    field :date, GraphQL::Types::ISO8601Date, 'In the program time zone.', null: false
    field :time_zone, String, null: false
    field :starts_at, GraphQL::Types::ISO8601DateTime, method: :scheduled_start, null: false
    field :scheduled_ends_at, GraphQL::Types::ISO8601DateTime
    field :ends_at, GraphQL::Types::ISO8601DateTime, null: false
    field :reason, String, 'Why it was canceled or rescheduled.'
    field :changed_at, GraphQL::Types::ISO8601DateTime
    field :changed_by_id, ID
    field :previous_booking, BookingType, 'The booking this one replaced.'
    field :attendance_confirmed_at, GraphQL::Types::ISO8601DateTime
    field :attendance_confirmed_by_id, ID
    field :gender_override_reason, String
    field :created_by_id, ID
  end
end
