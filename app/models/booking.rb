# frozen_string_literal: true

class Booking
  include Mongoid::Document
  include Mongoid::Timestamps
  include BookingAttendance

  class HistoryRetained < StandardError; end

  belongs_to :program, inverse_of: :bookings
  belongs_to :user, inverse_of: nil
  belongs_to :previous_booking, class_name: 'Booking', inverse_of: nil, optional: true
  field :date, type: Date
  field :time_zone, type: String
  field :ends_at, type: Time
  field :status, type: String, default: 'confirmed'
  field :reason, type: String
  field :changed_at, type: Time
  field :changed_by_id, type: BSON::ObjectId
  field :starts_at, type: Time
  field :scheduled_ends_at, type: Time
  field :time_changes, type: Array, default: []
  field :created_by_id, type: BSON::ObjectId
  field :gender_override_reason, type: String
  field :lock_version, type: Integer, default: 0

  attr_readonly :program_id, :user_id, :date, :time_zone, :ends_at, :starts_at, :scheduled_ends_at, :time_changes,
                :previous_booking_id,
                :created_by_id, :gender_override_reason, :lock_version
  index({ program_id: 1, user_id: 1, date: -1, _id: -1 })
  index({ program_id: 1, status: 1, ends_at: 1 })
  index({ program_id: 1, date: -1, _id: -1 })
  index({ program_id: 1, ends_at: 1, _id: 1 })
  index({ user_id: 1, status: 1, ends_at: 1 })
  index({ user_id: 1, date: -1, _id: -1 })
  scope :upcoming, -> { where(status: 'confirmed', :ends_at.gt => Time.current) }
  validates :date, :ends_at, :time_zone, presence: true
  validates :status, inclusion: { in: %w[confirmed canceled rescheduled] }
  validates :reason, presence: true, length: { maximum: 2000 }, if: -> { status != 'confirmed' }
  before_destroy do
    errors.add(:base, 'Booking history is retained.')
    throw(:abort)
  end

  def display_status
    return status.humanize unless status == 'confirmed'
    return 'Completed' if ends_at <= Time.current

    attendance_confirmed? ? 'Confirmed' : 'Booked'
  end

  def scheduled_start
    starts_at || ProgramSchedule.local_start(date, '18:30', time_zone)
  end

  def assert_version!(version)
    return if version.to_s == lock_version.to_s && status == 'confirmed' && ends_at > Time.current

    raise BookingMutation::Stale, program.message('bookings.stale')
  end

  def change_time!(start, explanation, actor, session:, scheduled_end: scheduled_ends_at)
    return if scheduled_start == start && scheduled_ends_at == scheduled_end

    change = { from: scheduled_start, to: start, reason: explanation, changed_at: Time.current,
               changed_by_id: actor.id, from_end: scheduled_ends_at, to_end: scheduled_end }
    expiry = scheduled_end || (date + 1).in_time_zone(time_zone).utc
    atomic_change!(
      { '$set' => { starts_at: start, scheduled_ends_at: scheduled_end, ends_at: expiry, updated_at: Time.current },
        '$push' => { time_changes: change } }, session: session
    )
    update_claim_expiry!(expiry, session)
    BookingNotification.record(self, 'booking_changed', actor_id: actor.id)
  end

  def close!(new_status, explanation, actor, session:)
    atomic_change!(
      { '$set' => { status: new_status, reason: explanation, changed_at: Time.current,
                    changed_by_id: actor.id, updated_at: Time.current } }, session: session
    )
    BookingNotification.record(self, 'booking_canceled', actor_id: actor.id) if new_status == 'canceled'
  end

  def delete(*)
    raise HistoryRetained, 'Booking history cannot be deleted.'
  end

  def self.delete_all(*)
    raise HistoryRetained, 'Booking history cannot be deleted.'
  end

  private

  def update_claim_expiry!(expiry, session)
    result = BookingClaim.collection.find(booking_id: id).update_one({ '$set' => { ends_at: expiry } },
                                                                     session: session)
    raise BookingMutation::Conflict, program.message('bookings.conflict') unless result.matched_count == 1
  end

  def atomic_change!(changes, session:)
    version = lock_version.zero? ? { '$in' => [nil, 0] } : lock_version
    selector = { _id: id, status: 'confirmed', ends_at: { '$gt' => Time.current }, lock_version: version }
    result = self.class.collection.find(selector).update_one(
      changes.merge('$inc' => { lock_version: 1 }), session: session
    )
    raise BookingMutation::Stale, program.message('bookings.stale') unless result.modified_count == 1

    reload
    GoogleCalendarSync.enqueue(self, session: session)
    self
  end
end
