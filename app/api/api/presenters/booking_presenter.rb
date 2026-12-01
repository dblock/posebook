# frozen_string_literal: true

module Api
  module Presenters
    # A booking in a program the token's user manages. The participant is on the linked person.
    class BookingPresenter < Base
      represents Booking, exclude: {
        program_id: 'The program is in the path and the program link.',
        time_changes: 'Rescheduling history; shown on the web booking page.',
        attendance_changes: 'Attendance history; shown on the web booking page.'
      }

      field :user_id, 'Person ID.'
      field :status, 'confirmed, canceled, or rescheduled.'
      field :display_status, 'Status as shown on the web, such as Booked, Confirmed, or Completed.', type: String
      field :date, 'Session date in the program time zone.'
      field :time_zone, 'IANA time zone.'
      field :starts_at, 'Start time; the program start time on the date for older bookings.', from: :scheduled_start
      field :scheduled_ends_at, 'Scheduled end time, if any.'
      field :ends_at, 'End time; a confirmed booking is upcoming until then.'
      field :reason, 'Why the booking was canceled or rescheduled, if it was.'
      field :changed_at, 'When the status last changed, if it did.'
      field :changed_by_id, 'User ID of whoever last changed the status, if anyone.'
      field :previous_booking_id, 'ID of the booking this one replaced, if any.'
      field :attendance_confirmed_at, 'When attendance was confirmed, if it was.'
      field :attendance_confirmed_by_id, 'User ID of whoever confirmed attendance, if anyone.'
      field :gender_override_reason, 'Why a consecutive-gender rule was overridden, if it was.'
      field :created_by_id, 'User ID of whoever made the booking.'
      field :created_at, 'Booked.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, "/programs/#{represented.program_id}/bookings/#{represented.id}") }
      link(:person) { |opts| api_url(opts, "/people/#{represented.user_id}") }
      link(:program) { |opts| api_url(opts, "/programs/#{represented.program_id}") }
      link(:previous) do |opts|
        api_url(opts, "/programs/#{represented.program_id}/bookings/#{represented.previous_booking_id}") if
          represented.previous_booking_id
      end
      link(:alternate) { |opts| web_link(opts, "/programs/#{represented.program_id}/bookings/#{represented.id}") }
    end
  end
end
