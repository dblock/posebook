# frozen_string_literal: true

# An encrypted Google OAuth refresh token and the clients it authorizes.
module GoogleRefreshToken
  extend ActiveSupport::Concern

  included do
    field :encrypted_refresh_token, type: String
  end

  def refresh_token=(token)
    self.encrypted_refresh_token = encryptor.encrypt_and_sign(token)
  end

  def people_service
    GoogleCalendarConnection.people_service(authorization)
  end

  private

  def authorization
    GoogleCalendarConnection.credentials.tap do |auth|
      auth.refresh_token = encryptor.decrypt_and_verify(encrypted_refresh_token)
    end
  end

  def encryptor
    key = Rails.application.key_generator.generate_key('google-calendar-refresh-token', 32)
    ActiveSupport::MessageEncryptor.new(key, cipher: 'aes-256-gcm')
  end
end
