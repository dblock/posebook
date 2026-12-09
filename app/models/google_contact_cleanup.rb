# frozen_string_literal: true

# Removes a program's contacts and labels from a Google account after the program stops syncing contacts there:
# contacts sync turned off, the calendar disconnected, or a different Google account connected. It keeps its own
# copy of the account's refresh token until the removal finishes, then forgets it. After a week without finishing,
# for example because the token was revoked, it gives up and leaves the remaining contacts in Google.
class GoogleContactCleanup
  include Mongoid::Document
  include Mongoid::Timestamps
  include GoogleRefreshToken

  LIFETIME = 7.days

  belongs_to :program, inverse_of: nil
  field :google_account_id, type: String
  field :expires_at, type: Time
  index({ google_account_id: 1, program_id: 1 }, unique: true)

  # Runs the block that changes the connection, then starts removing its contacts if they no longer sync to the
  # Google account they synced to before.
  def self.retire(connection)
    account = connection.google_account_id
    token = connection.encrypted_refresh_token
    yield
    return if connection.syncs_contacts_to?(account)
    return unless account && token && labels(account, connection.program_id).exists?

    hold(account, connection.program_id, token)
    labeled(account, connection.program_id).each { |user_id| GoogleContact.enqueue(account, user_id) }
    GoogleContact.wake(Time.current)
  end

  def self.hold(account, program_id, token)
    now = Time.current
    collection.find(google_account_id: account, program_id: program_id).update_one(
      { '$set' => { encrypted_refresh_token: token, expires_at: now + LIFETIME,
                    updated_at: now },
        '$setOnInsert' => { _id: BSON::ObjectId.new, created_at: now } }, upsert: true
    )
  end
  private_class_method :hold

  def self.process_all
    each(&:advance)
  end

  def self.labels(account, program_id)
    GoogleContactLabel.where(google_account_id: account, program_id: program_id)
  end

  def self.labeled(account, program_id)
    GoogleContact.where(google_account_id: account, :label_ids.in => labels(account, program_id).distinct(:_id))
                 .distinct(:user_id)
  end

  def advance
    return destroy if syncing_again?
    return expire if expires_at <= Time.current
    return if self.class.labeled(google_account_id, program_id).any?

    remove_labels
    destroy
    SystemEvent.info('google_contact_cleanup_finished', program_id: program_id)
  rescue Google::Apis::Error, Signet::AuthorizationError
    nil
  end

  private

  def syncing_again?
    GoogleCalendarConnection.with_contacts_access
                            .exists?(google_account_id: google_account_id, program_id: program_id, sync_contacts: true)
  end

  def remove_labels
    service = people_service
    self.class.labels(google_account_id, program_id).each do |label|
      label.remove(service)
    end
  end

  # Stops retrying contacts that could not be removed, so they wait for the account to connect again.
  def expire
    users = self.class.labeled(google_account_id, program_id)
    GoogleContact.where(google_account_id: google_account_id, :user_id.in => users).set(due_at: nil)
    destroy
    SystemEvent.error('google_contact_cleanup_expired', program_id: program_id)
  end
end
