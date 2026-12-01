# frozen_string_literal: true

module Api
  # Every stored model is either served by the API or listed here; spec/api/coverage_spec.rb enforces it, and each
  # presenter must expose or exclude every stored field. Add new models and fields to the API in the same change.
  module Coverage
    INTERNAL = {
      ApiToken => 'API credentials; managed on Profile > Security so secrets never travel through the API.',
      ApplicationRegistration => 'Single-use email verification for applications.',
      BookingClaim => 'Booking concurrency ledger.',
      BookingNotification => 'Email delivery outbox for booking notices.',
      Delayed::Backend::Mongoid::Job => 'Background job queue.',
      EmailDelivery => 'Transactional email outbox.',
      GoogleCalendarSync => 'Google Calendar synchronization state.',
      GoogleContact => 'Google Contacts synchronization state.',
      GoogleContactCleanup => 'Encrypted Google OAuth refresh token kept until synced contacts are removed.',
      GoogleContactLabel => 'Google Contacts label synchronization state.',
      RecurringJobSchedule => 'Background job scheduler state.'
    }.freeze

    # Not exposed yet. Each API change exposes models and removes them here; this list must end empty.
    PENDING = [
      Booking, CoordinatorInvitation, GoogleCalendarConnection, HistoryTracker, NotificationDefaults,
      ParticipantApplication, ParticipantInvitation, ParticipationEvent, ProfilePhoto, ProgramMembership, ProgramPhoto,
      ProgramScheduleException, SystemEvent, Venue, VenueMembership, VenuePhoto
    ].freeze

    module_function

    def models
      Rails.application.eager_load!
      Mongoid.models.select(&:name).reject { it.name.start_with?('Mongoid::') }
    end

    def presenters
      Rails.application.eager_load!
      Presenters::Base.descendants.select(&:model)
    end
  end
end
