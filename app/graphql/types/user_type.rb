# frozen_string_literal: true

module Types
  # A user: you, or a person in a program you manage, with the contact details coordinators see on the web. Account
  # settings are null on other users.
  class UserType < BaseObject
    exposes User, exclude: {
      email_change_digest: 'Secret.', email_change_expires_at: 'Part of a pending email change; see pendingEmail.',
      password_digest: 'Secret.', password_reset_digest: 'Secret.', password_reset_expires_at: 'Part of a secret.',
      session_version: 'Session revocation counter.'
    }

    # An account setting, null on other users.
    def self.own(name, type, description)
      field name, type, "#{description} Only on your own user."
      define_method(name) { object.public_send(name) if object == context[:current_user] }
    end

    field :name, String, null: false
    field :display_name, String
    field :email, String, null: false
    field :phone, String, 'E.164.'
    field :gender, String
    field :active, Boolean, null: false
    field :instagram_handle, String, 'Shown on other users only when they allow tagging and are active.'
    field :instagram_tagging_allowed, Boolean, null: false
    field :primary_profile_photo_id, ID
    own :roles, [String], 'System roles, such as system_admin.'
    own :pending_email, String, 'Email address awaiting verification.'
    own :email_verified_at, GraphQL::Types::ISO8601DateTime, 'When the email address was verified.'
    own :booking_reminders_enabled, Boolean, 'Whether booking reminders are emailed.'
    own :application_reminders_enabled, Boolean, 'Whether application reminders are emailed.'
    own :coordinator_notifications_enabled, Boolean, 'Whether coordinator alerts are emailed.'

    def instagram_handle = object == context[:current_user] ? object.instagram_handle : object.public_instagram_handle
  end
end
