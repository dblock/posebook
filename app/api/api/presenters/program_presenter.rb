# frozen_string_literal: true

module Api
  module Presenters
    # A program the token's user manages, including manager-only settings such as pay and instructions.
    class ProgramPresenter < Base
      represents Program, exclude: {
        notification_settings: 'Notification templates and timing; managed on the web.',
        schedule_revision: 'Internal schedule change counter.'
      }

      field :slug, 'URL slug.', type: String
      field :name, 'Name.'
      field :venue_id, 'Venue ID.'
      field :program_label, 'Label for the program, such as Session.'
      field :participant_label, 'Label for participants, such as Model.'
      field :active, 'Whether the program accepts bookings.'
      field :time_zone, 'IANA time zone.'
      field :available_weekdays, 'Weekdays with sessions, 0 for Sunday through 6 for Saturday.'
      field :start_time, 'Session start time, HH:MM.'
      field :end_time, 'Session end time, HH:MM, if any.'
      field :first_bookable_date, 'First bookable date, if any.'
      field :booking_horizon_months, 'Months ahead participants may book.'
      field :no_consecutive_genders, 'Whether consecutive sessions need different genders.'
      field :calendar_invitation_lead_minutes, 'Minutes before a session that calendar invitations go out.'
      field :pay, 'Pay, as a decimal string.'
      field :description, 'Public description, Markdown.'
      field :instructions, 'Private instructions for participants, Markdown.'
      field :applications_enabled, 'Whether the program accepts applications.'
      field :application_instructions, 'Instructions shown on the application form, Markdown.'
      field :application_message_placeholder, 'Placeholder for the application message.'
      field :primary_photo_id, 'Primary photo ID, if any.'
      field :created_at, 'Created.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, "/programs/#{represented.id}") }
      link(:venue) { |opts| api_url(opts, "/venues/#{represented.venue_id}") }
      link(:participants) { |opts| api_url(opts, "/programs/#{represented.id}/participants") }
      link(:photos) { |opts| api_url(opts, "/programs/#{represented.id}/photos") }
      link(:bookings) { |opts| api_url(opts, "/programs/#{represented.id}/bookings") }
      link(:alternate) { |opts| web_link(opts, "/programs/#{represented.slug}") }
    end
  end
end
