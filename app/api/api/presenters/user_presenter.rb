# frozen_string_literal: true

module Api
  module Presenters
    # A user: the token's own account, or a person in a program it manages, with the contact details coordinators see
    # on the web. Account settings appear only on the token's own user.
    class UserPresenter < Base
      # Whether the user is the token's user.
      def self.own?(user) = user == Current.user

      # Exposes an account setting only on the token's own user.
      def self.own(name, desc)
        field name, "#{desc} Only on your own user.", from: ->(user) { user.public_send(name) if own?(user) }
      end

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
      own :pending_email, 'Email address awaiting verification, if any.'
      own :email_verified_at, 'When the email address was verified.'
      field :phone, 'Phone number in E.164 format, if provided.'
      field :gender, 'Gender, if provided.'
      own :roles, 'System roles, such as system_admin.'
      field :active, 'Whether the account is active.'
      field :instagram_handle, 'Instagram handle; on other users, only when they allow tagging and are active.',
            from: ->(user) { own?(user) ? user.instagram_handle : user.public_instagram_handle }
      field :instagram_tagging_allowed, 'Whether the user may be tagged on Instagram.'
      field :primary_profile_photo_id, 'Primary profile photo ID, if any.'
      own :booking_reminders_enabled, 'Whether booking reminders are emailed.'
      own :application_reminders_enabled, 'Whether application reminders are emailed.'
      own :coordinator_notifications_enabled, 'Whether coordinator alerts are emailed.'
      field :created_at, 'Created.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, "/users/#{represented.id}") }
      link(:photos) { |opts| api_url(opts, "/users/#{represented.id}/photos") }
      link(:alternate) do |opts|
        web_link(opts, self.class.own?(represented) ? '/profile' : "/participants/#{represented.id}")
      end
    end
  end
end
