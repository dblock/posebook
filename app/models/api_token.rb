# frozen_string_literal: true

# A personal API token acts as its user with the same permissions as the web pages. Only a SHA-256 digest of the
# high-entropy secret is stored; the secret is shown once when created. A token records its user's session version and
# stops working whenever that changes, so it is revoked by the same events that sign out other sessions.
class ApiToken
  include Mongoid::Document
  include Mongoid::Timestamps

  PREFIX = 'posebook_'
  ACCESS = %w[read read_write].freeze
  LIMIT = 20
  USE_PRECISION = 1.minute

  field :name, type: String
  field :access, type: String, default: 'read'
  field :digest, type: String
  field :last_used_at, type: Time
  field :session_version, type: String

  belongs_to :user, inverse_of: nil

  index({ digest: 1 }, unique: true)
  index({ user_id: 1, created_at: -1, _id: -1 })

  scope :for_user, ->(user) { where(user_id: user.id).order_by(created_at: :desc, _id: :desc) }

  validates :name, presence: true, length: { maximum: 100 }
  validates :access, inclusion: { in: ACCESS }
  validate :within_limit, on: :create

  attr_reader :secret

  before_validation :generate_secret, on: :create

  def self.authenticate(authorization)
    secret = authorization.to_s[/\ABearer (#{PREFIX}[A-Za-z0-9_-]+)\z/o, 1]
    return unless secret

    token = includes(:user).where(digest: digest_of(secret)).first
    return unless token&.user&.active? && token.session_version == token.user.session_version

    token.record_use
    token
  end

  def self.digest_of(secret)
    Digest::SHA256.hexdigest(secret)
  end

  def access_label = read_write? ? 'Read and Write' : 'Read Only'

  def read_write?
    access == 'read_write'
  end

  def allows?(request_method)
    read_write? || %w[GET HEAD OPTIONS].include?(request_method)
  end

  def record_use
    now = Time.current
    return if last_used_at && last_used_at > now - USE_PRECISION

    set(last_used_at: now)
  end

  private

  def generate_secret
    @secret = "#{PREFIX}#{SecureRandom.urlsafe_base64(32)}"
    self.digest = self.class.digest_of(@secret)
    self.session_version = user&.session_version
  end

  def within_limit
    return unless user && self.class.where(user_id: user.id).count >= LIMIT

    errors.add(:base, "You can have at most #{LIMIT} API tokens. Revoke one to create another.")
  end
end
