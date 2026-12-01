# frozen_string_literal: true

class GoogleCalendarConnection
  include Mongoid::Document
  include Mongoid::Timestamps

  belongs_to :program, inverse_of: nil
  belongs_to :connected_by, class_name: 'User', inverse_of: nil
  field :calendar_id, type: String
  field :encrypted_refresh_token, type: String
  field :enabled, type: Mongoid::Boolean, default: true
  field :sync_calendar, type: Mongoid::Boolean, default: true
  field :sync_contacts, type: Mongoid::Boolean, default: false
  # The Google account's stable OpenID subject, shared by every program connected with the same account.
  field :google_account_id, type: String
  field :granted_scopes, type: Array, default: []
  index({ program_id: 1 }, unique: true)
  index({ google_account_id: 1 })
  validates :calendar_id, presence: true
  validates :encrypted_refresh_token, presence: true, if: :enabled?
  validates :calendar_id, length: { maximum: 254 }

  OPENID_SCOPE = 'openid'
  CALENDAR_EVENTS_SCOPE = 'https://www.googleapis.com/auth/calendar.events'
  CALENDAR_LIST_SCOPE = 'https://www.googleapis.com/auth/calendar.calendarlist.readonly'
  CONTACTS_SCOPE = 'https://www.googleapis.com/auth/contacts'
  CALENDAR_SCOPES = [CALENDAR_EVENTS_SCOPE, CALENDAR_LIST_SCOPE].freeze
  # Contacts permission is always requested so Sync Contacts can be turned on later without asking Google again.
  SCOPES = [OPENID_SCOPE, *CALENDAR_SCOPES, CONTACTS_SCOPE].freeze

  scope :with_calendar_access, -> { where(enabled: true, granted_scopes: CALENDAR_EVENTS_SCOPE) }
  scope :with_contacts_access, -> { where(enabled: true, :google_account_id.ne => nil, granted_scopes: CONTACTS_SCOPE) }
  # Connections saved before the option existed have no field and keep synchronizing.
  scope :syncing_calendar, -> { with_calendar_access.where(:sync_calendar.ne => false) }

  def self.configured?
    %w[GOOGLE_CALENDAR_CLIENT_ID GOOGLE_CALENDAR_CLIENT_SECRET GOOGLE_CALENDAR_REDIRECT_URI]
      .all? { |name| ENV[name].present? }
  end

  def self.credentials
    Google::Auth::UserRefreshCredentials.new(
      client_id: ENV.fetch('GOOGLE_CALENDAR_CLIENT_ID'),
      client_secret: ENV.fetch('GOOGLE_CALENDAR_CLIENT_SECRET'),
      redirect_uri: ENV.fetch('GOOGLE_CALENDAR_REDIRECT_URI'), scope: SCOPES
    )
  end

  # The ID token comes straight from Google's token endpoint over TLS, so its claims need no signature check.
  def self.account_id(auth)
    payload = auth.id_token.to_s.split('.')[1]
    JSON.parse(Base64.urlsafe_decode64(payload))['sub'] if payload
  rescue ArgumentError, JSON::ParserError
    nil
  end

  def refresh_token=(token)
    self.encrypted_refresh_token = encryptor.encrypt_and_sign(token)
  end

  def service
    self.class.service(authorization)
  end

  def people_service
    self.class.people_service(authorization)
  end

  def calendar_access?
    enabled? && granted_scopes.include?(CALENDAR_EVENTS_SCOPE)
  end

  def contacts_access?
    enabled? && google_account_id.present? && granted_scopes.include?(CONTACTS_SCOPE)
  end

  def authorized?
    connected_by.active? && program.managed_by?(connected_by)
  end

  def self.service(auth)
    configure(Google::Apis::CalendarV3::CalendarService.new, auth)
  end

  def self.people_service(auth)
    configure(Google::Apis::PeopleV1::PeopleServiceService.new, auth)
  end

  def self.configure(client, auth)
    client.tap do
      client.authorization = auth
      client.client_options.open_timeout_sec = 10
      client.client_options.read_timeout_sec = 30
      client.request_options.retries = 0
    end
  end
  private_class_method :configure

  private

  def authorization
    self.class.credentials.tap do |auth|
      auth.refresh_token = encryptor.decrypt_and_verify(encrypted_refresh_token)
    end
  end

  def encryptor
    key = Rails.application.key_generator.generate_key('google-calendar-refresh-token', 32)
    ActiveSupport::MessageEncryptor.new(key, cipher: 'aes-256-gcm')
  end
end
