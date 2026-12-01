# frozen_string_literal: true

# One person's contact in one connected Google account. Posebook only changes or deletes contacts it created,
# writes only the fields it owns, and deletes a contact once it carries no Posebook labels.
class GoogleContact
  include Mongoid::Document
  include Mongoid::Timestamps
  include GoogleOutbox

  belongs_to :user, inverse_of: nil
  field :google_account_id, type: String
  field :resource_name, type: String
  field :label_ids, type: Array, default: []
  field :fingerprint, type: String
  field :photo_id, type: BSON::ObjectId
  index({ google_account_id: 1, user_id: 1 }, unique: true)
  index({ user_id: 1 })
  index({ label_ids: 1 })

  def self.enqueue(google_account_id, user_id, session: nil)
    now = Time.current
    collection.find(google_account_id: google_account_id, user_id: user_id).update_one(
      { '$set' => { due_at: now, updated_at: now }, '$inc' => { revision: 1 },
        '$setOnInsert' => { _id: BSON::ObjectId.new, synced_revision: 0, attempts: 0, label_ids: [],
                            created_at: now } }, upsert: true, session: session
    )
  end

  # Queues everyone the program's contact settings affect: its current roster and anyone carrying its labels.
  def self.enqueue_program(program, session: nil)
    connection = GoogleCalendarConnection.with_contacts_access.where(program_id: program.id).first
    return unless connection

    account = connection.google_account_id
    ((GoogleContactRoster.member_ids(program) - [connection.connected_by_id]) | labeled(account, program)).each do |id|
      enqueue(account, id, session: session)
    end
  end

  def self.labeled(account, program)
    labels = GoogleContactLabel.where(google_account_id: account, program_id: program.id).distinct(:_id)
    where(google_account_id: account, :label_ids.in => labels).distinct(:user_id)
  end
  private_class_method :labeled

  def deliver(token)
    roster = GoogleContactRoster.new(google_account_id, user)
    return finish(token) if resource_name.nil? && roster.labels.empty?

    connection = roster.credentials
    return retry_later(token, 'organizer access required') unless connection

    GoogleContactWriter.new(self, connection).write(roster)
    finish(token)
  rescue StandardError => e
    retry_later(token, e.class.name)
  end
end
