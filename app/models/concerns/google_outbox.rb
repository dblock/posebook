# frozen_string_literal: true

# A transactional outbox row delivered to Google by one leased worker at a time. Writers bump the revision in the
# same transaction as the change; delivery reloads current records by ID, so jobs never carry personal data.
module GoogleOutbox
  extend ActiveSupport::Concern

  included do
    field :revision, type: Integer, default: 0
    field :synced_revision, type: Integer, default: 0
    field :due_at, type: Time
    field :lease_until, type: Time
    field :lease_token, type: String
    field :attempts, type: Integer, default: 0
    field :last_error, type: String
    field :synced_at, type: Time
    index({ due_at: 1, lease_until: 1 })
  end

  class_methods do
    # Starts the sync job for work that is due at `at`, instead of waiting for the job's periodic poll.
    def wake(at, session: nil)
      RecurringJobSchedule.wake(sync_job_name, at, session: session)
    end

    # After a run, wakes the job for the earliest entry still waiting, such as a backlog beyond one run's limit or
    # a retry that an earlier wake covered, so the next run does not wait for the periodic poll.
    def wake_pending
      now = Time.current
      times = [earliest(due_at: { '$ne' => nil }, '$or' => [{ lease_until: nil }, { lease_until: { '$lte' => now } }]),
               earliest({ due_at: { '$ne' => nil }, lease_until: { '$gt' => now } }, :lease_until)].compact
      wake(times.min) if times.any?
    end

    def earliest(filter, field = :due_at)
      collection.find(filter).sort(field => 1).limit(1).first&.fetch(field.to_s)
    end
    private :earliest

    def process_next
      token = SecureRandom.hex(16)
      record = collection.find(
        due_at: { '$lte' => Time.current },
        '$or' => [{ lease_until: nil }, { lease_until: { '$lte' => Time.current } }]
      ).find_one_and_update(
        { '$set' => { lease_token: token, lease_until: 5.minutes.from_now } },
        return_document: :after, sort: { due_at: 1 }
      )
      return unless record

      find(record['_id']).deliver(token)
      record['_id']
    end
  end

  private

  def finish(token, **changes)
    collection.find(_id: id, lease_token: token).update_one(
      '$set' => changes.merge(synced_revision: revision, synced_at: Time.current, attempts: 0,
                              last_error: nil, lease_until: nil, lease_token: nil)
    )
    collection.find(_id: id, revision: revision, lease_token: nil).update_one('$set' => { due_at: nil })
  end

  def backoff(count) = [30 * (2**[count, 10].min), 3600].min.seconds

  # Records the failure, a redacted `ErrorReport` summary or a reason, reports it, and schedules the next attempt.
  def retry_later(token, failure)
    ErrorReport.notify(failure)
    count = attempts + 1
    retry_at = Time.current + backoff(count)
    collection.find(_id: id, lease_token: token).update_one(
      '$set' => { attempts: count, last_error: ErrorReport.summary(failure), lease_until: nil, lease_token: nil,
                  due_at: retry_at }
    )
    self.class.wake(retry_at)
  end
end
