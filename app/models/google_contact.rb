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
  # Set by the periodic check to confirm the contact and its labels still exist in Google.
  field :verify, type: Mongoid::Boolean, default: false
  index({ google_account_id: 1, user_id: 1 }, unique: true)
  index({ user_id: 1 })
  index({ label_ids: 1 })

  def self.sync_job_name = GoogleContactSyncJob.name

  def self.enqueue(google_account_id, user_id, session: nil, verify: false)
    now = Time.current
    changes = { due_at: now, updated_at: now }
    changes[:verify] = true if verify
    collection.find(google_account_id: google_account_id, user_id: user_id).update_one(
      { '$set' => changes, '$inc' => { revision: 1 },
        '$setOnInsert' => { _id: BSON::ObjectId.new, synced_revision: 0, attempts: 0, label_ids: [],
                            created_at: now } }, upsert: true, session: session
    )
    wake(now, session: session)
  end

  # Queues everyone the program's contact settings affect: its current roster and anyone carrying its labels.
  def self.enqueue_program(program, session: nil, verify: false)
    connection = GoogleCalendarConnection.with_contacts_access.where(program_id: program.id).first
    return unless connection

    account = connection.google_account_id
    ((GoogleContactRoster.member_ids(program) - [connection.connected_by_id]) | labeled(account, program)).each do |id|
      enqueue(account, id, session: session, verify: verify)
    end
  end

  def self.labeled(account, program)
    labels = GoogleContactLabel.where(google_account_id: account, program_id: program.id).distinct(:_id)
    where(google_account_id: account, :label_ids.in => labels).distinct(:user_id)
  end
  private_class_method :labeled

  # Confirms that every syncing program's labels and contacts still exist in Google, recreating any deleted there.
  def self.reconcile
    GoogleCalendarConnection.with_contacts_access.where(sync_contacts: true).includes(:program, :connected_by)
                            .select(&:authorized?).each do |connection|
      verify_labels(connection)
      enqueue_program(connection.program, verify: true)
    end
    GoogleContactCleanup.process_all
  end

  def self.verify_labels(connection)
    service = connection.people_service
    GoogleContactLabel.where(google_account_id: connection.google_account_id, program_id: connection.program_id)
                      .each_entry { |label| label.verify(service) }
  rescue Google::Apis::Error, Signet::AuthorizationError => e
    ErrorReport.notify(e)
    SystemEvent.error('google_contact_check_failed', program_id: connection.program_id, error: e)
  end
  private_class_method :verify_labels

  # Users whose contacts failed to sync for the programs' connections, with the latest redacted error summary.
  def self.failures(programs)
    accounts = GoogleCalendarConnection.with_contacts_access.where(sync_contacts: true,
                                                                   :program_id.in => programs.map(&:id))
                                       .distinct(:google_account_id)
    where(:google_account_id.in => accounts, :attempts.gt => 0).pluck(:user_id, :last_error).to_h
  end

  def deliver(token)
    roster = GoogleContactRoster.new(google_account_id, user)
    return finish(token) if resource_name.nil? && roster.labels.empty?

    connection = roster.credentials
    return retry_later(token, 'organizer access required') unless connection

    write(roster, connection, token)
  rescue StandardError => e
    fail_delivery(token, e)
  end

  private

  def write(roster, connection, token)
    GoogleContactWriter.new(self, connection).write(roster)
    SystemEvent.info('google_contact_recovered', user_id: user_id) if attempts.positive?
    finish(token, verify: false)
  end

  # Records an event on the first failure only, so retries do not flood the log.
  def fail_delivery(token, error)
    SystemEvent.error('google_contact_failed', user_id: user_id, error: error) if attempts.zero?
    retry_later(token, error)
  end
end
