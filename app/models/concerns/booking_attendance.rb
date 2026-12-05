# frozen_string_literal: true

module BookingAttendance
  extend ActiveSupport::Concern

  included do
    field :attendance_confirmed_at, type: Time
    field :attendance_confirmed_by_id, type: BSON::ObjectId
    field :attendance_changes, type: Array, default: []
    attr_readonly :attendance_confirmed_at, :attendance_confirmed_by_id, :attendance_changes
    # Set by BookingTimingSnapshot on bookings a read-only page renders; never set on bookings a mutation loads.
    attr_accessor :timing_snapshot
  end

  def attendance_confirmed?
    status == 'confirmed' && attendance_confirmed_at.present?
  end

  def confirmation_opens_on
    confirmation_opens_at.in_time_zone(time_zone).to_date
  end

  def confirmation_open?
    status == 'confirmed' && scheduled_start > Time.current && Time.current >= confirmation_opens_at
  end

  def attendance_overdue?
    status == 'confirmed' && ends_at > Time.current && rescheduling_locked? && !attendance_confirmed?
  end

  def rescheduling_locked?
    booking_today >= date - 5
  end

  def record_attendance!(confirmed, actor, explanation, session:, notify: true)
    return if attendance_confirmed? == confirmed

    change = { confirmed: confirmed, changed_at: Time.current, changed_by_id: actor.id, reason: explanation }
    atomic_change!(
      { '$set' => attendance_fields(confirmed, actor), '$push' => { attendance_changes: change } }, session: session
    )
    return unless notify

    BookingNotification.record(self, confirmed ? 'attendance_confirmed' : 'attendance_cleared', actor_id: actor.id)
  end

  private

  def confirmation_opens_at
    return timing_snapshot.confirmation_opens_at(self) if timing_snapshot

    BookingNotificationTiming.new(self).confirmation_opens_at
  end

  def attendance_fields(confirmed, actor)
    { attendance_confirmed_at: confirmed ? Time.current : nil,
      attendance_confirmed_by_id: confirmed ? actor.id : nil, updated_at: Time.current }
  end

  def booking_today
    Time.current.in_time_zone(time_zone).to_date
  end
end
