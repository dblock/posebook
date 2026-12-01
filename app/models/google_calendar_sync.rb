# frozen_string_literal: true

class GoogleCalendarSync
  include Mongoid::Document
  include Mongoid::Timestamps
  include GoogleOutbox
  include GoogleCalendarQueue

  belongs_to :program, inverse_of: nil
  belongs_to :booking, inverse_of: nil
  field :fingerprint, type: String
  %i[rsvp_status rsvp_calendar_id rsvp_fingerprint].each { |name| field name, type: String }
  field :rsvp_checked_at, type: Time
  field :rsvp_booking_id, type: BSON::ObjectId
  index({ program_id: 1 })

  def self.enqueue(booking, session: nil)
    return unless GoogleCalendarConnection.syncing_calendar.exists?(program_id: booking.program_id)

    root = booking
    root = root.previous_booking while root.previous_booking_id
    collection.find(_id: root.id).update_one(
      { '$set' => { program_id: booking.program_id, booking_id: booking.id, due_at: Time.current,
                    updated_at: Time.current },
        '$inc' => { revision: 1 },
        '$setOnInsert' => { synced_revision: 0, attempts: 0,
                            created_at: Time.current } }, upsert: true, session: session
    )
  end

  def deliver(token)
    connection = calendar_connection
    return finish(token) unless connection
    return fail_delivery(token, 'organizer access required') unless connection.authorized?

    connection.sync_calendar? ? synchronize(connection, token) : remove(connection, token)
    SystemEvent.info('google_calendar_recovered', program_id: program_id) if attempts.positive?
  rescue StandardError => e
    # Provider errors may contain contacts or tokens; persist only a safe classification.
    fail_delivery(token, e.class.name)
  end

  def event_id
    "posebook#{id}"
  end

  def payload_fingerprint(connection, payload = GoogleCalendarEvent.new(booking, connection).build)
    Digest::SHA256.hexdigest("#{connection.calendar_id}:#{payload.to_json}")
  end

  private

  def calendar_connection
    GoogleCalendarConnection.with_calendar_access.where(program_id: program_id).first
  end

  # Records an event on the first failure only, so retries do not flood the log.
  def fail_delivery(token, classification)
    SystemEvent.error('google_calendar_failed', program_id: program_id, message: classification) if attempts.zero?
    retry_later(token, classification)
  end

  def synchronize(connection, token)
    return deliver_event(connection, token) unless booking.status == 'canceled'

    cancel(connection.service, connection.calendar_id)
    finish(token, fingerprint: nil)
  end

  def deliver_event(connection, token)
    payload = GoogleCalendarEvent.new(booking, connection).build
    digest = payload_fingerprint(connection, payload)
    save_event(connection.service, connection.calendar_id, payload) unless digest == fingerprint
    finish(token, fingerprint: digest)
  end

  def save_event(service, calendar_id, payload)
    payload.id = event_id
    service.insert_event(calendar_id, payload, send_updates: 'all')
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 409

    service.update_event(calendar_id, event_id, payload, send_updates: 'all')
  end

  def cancel(service, calendar_id)
    service.delete_event(calendar_id, event_id, send_updates: 'all')
  rescue Google::Apis::ClientError => e
    raise unless [404, 410].include?(e.status_code)
  end
end
