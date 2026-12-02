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

  # Records the failure, a redacted `ErrorReport` summary or a reason, reports it, and schedules the next attempt.
  def retry_later(token, failure)
    ErrorReport.notify(failure)
    count = attempts + 1
    collection.find(_id: id, lease_token: token).update_one(
      '$set' => { attempts: count, last_error: ErrorReport.summary(failure), lease_until: nil, lease_token: nil,
                  due_at: Time.current + [30 * (2**[count, 10].min), 3600].min.seconds }
    )
  end
end
