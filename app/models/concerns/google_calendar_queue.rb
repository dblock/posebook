# frozen_string_literal: true

# Queues calendar outbox work for whole programs. Turning off a connection's calendar sync cancels upcoming
# synchronized events and leaves past ones as a record of what happened.
module GoogleCalendarQueue
  extend ActiveSupport::Concern

  class_methods do
    def reconcile(program_ids = nil)
      connections = GoogleCalendarConnection.syncing_calendar
      connections = connections.in(program_id: program_ids) if program_ids
      Booking.upcoming.in(program_id: connections.distinct(:program_id)).each { |booking| enqueue(booking) }
    end

    # Queues cancellation of the program's upcoming synchronized events.
    def withdraw(program_id)
      bookings = Booking.upcoming.where(program_id: program_id).pluck(:id)
      now = Time.current
      collection.update_many(
        { program_id: program_id, booking_id: { '$in' => bookings }, fingerprint: { '$ne' => nil } },
        { '$set' => { due_at: now, updated_at: now }, '$inc' => { revision: 1 } }
      )
      wake(now)
    end
  end

  private

  def remove(connection, token)
    return finish(token) unless fingerprint && booking.status == 'confirmed' && booking.ends_at > Time.current

    cancel(connection.service, connection.calendar_id)
    finish(token, fingerprint: nil)
  end
end
