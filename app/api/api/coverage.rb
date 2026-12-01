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
      GoogleCalendarConnection => 'Encrypted Google OAuth refresh token; connected and managed on the web.',
      GoogleCalendarSync => 'Google Calendar synchronization state.',
      GoogleContact => 'Google Contacts synchronization state.',
      GoogleContactCleanup => 'Encrypted Google OAuth refresh token kept until synced contacts are removed.',
      GoogleContactLabel => 'Google Contacts label synchronization state.',
      HistoryTracker => 'Audit log behind the web History pages; resources expose their current state.',
      NotificationDefaults => 'Site-wide notification templates; managed by system admins on the web.',
      ParticipationEvent => 'Participant join, pause, and removal log; participants expose their current state.',
      RecurringJobSchedule => 'Background job scheduler state.',
      SystemEvent => 'Operational error and recovery log; system admins review it under Admin, Events.'
    }.freeze

    # Models not exposed yet. A change that exposes one, or moves it to INTERNAL, removes it here.
    PENDING = [
      CoordinatorInvitation, ParticipantApplication, ParticipantInvitation, ProgramScheduleException, VenueMembership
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
