# frozen_string_literal: true

module Types
  # A program you manage, with manager-only settings such as pay and instructions.
  class ProgramType < BaseObject
    exposes Program, exclude: {
      _slugs: 'See slug.', custom_slug: 'See slug.', schedule_revision: 'Internal change counter.',
      notification_settings: 'Managed on the web.'
    }

    field :slug, String, null: false
    field :name, String, null: false
    field :venue, VenueType, null: false
    field :program_label, String, null: false
    field :participant_label, String, null: false
    field :active, Boolean, null: false
    field :time_zone, String, 'IANA time zone.', null: false
    field :available_weekdays, [String], '0 for Sunday through 6 for Saturday.', null: false
    field :start_time, String, 'HH:MM.', null: false
    field :end_time, String, 'HH:MM.'
    field :first_bookable_date, GraphQL::Types::ISO8601Date
    field :booking_horizon_months, Integer, null: false
    field :no_consecutive_genders, [String], null: false
    field :calendar_invitation_lead_minutes, Integer, null: false
    field :pay, String, 'Decimal.', null: false
    field :description, String, 'Markdown.'
    field :instructions, String, 'Private instructions for participants, Markdown.'
    field :applications_enabled, Boolean, null: false
    field :application_instructions, String, 'Markdown.'
    field :application_message_placeholder, String
    field :primary_photo_id, ID
    paged :memberships, ProgramMembershipType, 'Coordinators and participants, oldest first.' do
      argument :role, String, 'participant or program_coordinator.', required: false
    end
    paged :bookings, BookingType, 'Bookings by end time.' do
      argument :status, String, 'confirmed, canceled, or rescheduled.', required: false
      argument :ends_after, GraphQL::Types::ISO8601DateTime, required: false
      argument :ends_before, GraphQL::Types::ISO8601DateTime, required: false
      argument :descending, Boolean, 'Latest first.', required: false
    end

    def memberships(cursor: nil, role: nil)
      memberships = object.memberships.includes(:user)
      page((role ? memberships.where(roles: role) : memberships).order_by(created_at: :asc), cursor)
    end

    def bookings(cursor: nil, status: nil, ends_after: nil, ends_before: nil, descending: false)
      bookings = object.bookings.includes(:user)
      bookings = bookings.where(status:) if status
      bookings = bookings.where(:ends_at.gt => ends_after) if ends_after
      bookings = bookings.where(:ends_at.lte => ends_before) if ends_before
      page(bookings.order_by(ends_at: descending ? :desc : :asc), cursor)
    end
  end
end
