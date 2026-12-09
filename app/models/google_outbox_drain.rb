# frozen_string_literal: true

# Delivers due Google Calendar and Contacts outbox entries from the worker loop and advances contact cleanups. The
# outbox is the queue: an idle cycle costs a few indexed reads, not a job row per poll. Each entry keeps its own
# lease, revision, and retry schedule, so delivery stays at least once and safe across competing workers.
module GoogleOutboxDrain
  LIMIT = 100
  QUEUE = 'calendar'

  def self.run
    return unless runs_here?

    guard { LIMIT.times { break unless GoogleCalendarSync.process_next } }
    guard { LIMIT.times { break unless GoogleContact.process_next } }
    guard { GoogleContactCleanup.process_all }
  end

  # A worker limited to other queues leaves the outbox to the workers that serve `calendar`.
  def self.runs_here?
    Delayed::Worker.queues.empty? || Delayed::Worker.queues.include?(QUEUE)
  end

  # One failing step must not stop the worker or skip the others; its entry retries from the outbox.
  def self.guard
    yield
  rescue StandardError => e
    ErrorReport.notify(e)
  end
  private_class_method :guard
end
