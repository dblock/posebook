# frozen_string_literal: true

module Api
  module Presenters
    # The token's own account.
    class UserPresenter < Base
      represents User, exclude: {
        email_change_digest: 'Secret.',
        email_change_expires_at: 'Part of a pending email change; see pending_email.',
        password_digest: 'Secret.',
        password_reset_digest: 'Secret.',
        password_reset_expires_at: 'Part of a password reset secret.',
        session_version: 'Session revocation counter.'
      }

      field :name, 'Account name.'
      field :display_name, 'Public name.'
      field :email, 'Email address.'
      field :pending_email, 'Email address awaiting verification, if any.'
      field :email_verified_at, 'When the email address was verified.'
      field :phone, 'Phone number.'
      field :gender, 'Gender.'
      field :roles, 'System roles, such as system_admin.'
      field :active, 'Whether the account is active.'
      field :instagram_handle, 'Instagram handle, if any.'
      field :instagram_tagging_allowed, 'Whether the account may be tagged on Instagram.'
      field :primary_profile_photo_id, 'Primary profile photo ID, if any.'
      field :booking_reminders_enabled, 'Whether booking reminders are emailed.'
      field :application_reminders_enabled, 'Whether application reminders are emailed.'
      field :coordinator_notifications_enabled, 'Whether coordinator alerts are emailed.'
      field :created_at, 'Created.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, '/user') }
      link(:programs) { |opts| api_url(opts, '/programs') }
      link(:profile) { |opts| web_link(opts, '/profile') }
    end
  end
end
