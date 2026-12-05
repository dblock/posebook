# frozen_string_literal: true

# Request-local reads behind confirmation timing for the bookings on one read-only page. Mutations and jobs load
# their own bookings, which carry no snapshot, and so compute timing from fresh state.
class BookingTimingSnapshot
  def self.preload(bookings)
    snapshot = new(bookings)
    bookings.each { |booking| booking.timing_snapshot = snapshot }
  end

  def initialize(bookings)
    @bookings = bookings
    @opening_times = {}
  end

  def confirmation_opens_at(booking)
    @opening_times[booking.id] ||= BookingNotificationTiming.new(booking, snapshot: self).confirmation_opens_at
  end

  def notification_defaults
    @notification_defaults ||= NotificationDefaults.current.notification_settings
  end

  def schedule_exceptions(program_id)
    @schedule_exceptions ||= ProgramScheduleException.where(:program_id.in => @bookings.map(&:program_id).uniq)
                                                     .group_by(&:program_id)
    @schedule_exceptions.fetch(program_id, [])
  end

  # Sessions outside the batched read, such as the day before a daylight-saving gap, fall back to their own read.
  def confirmed_booking(program_id, date)
    preceding_bookings.fetch([program_id, date]) do
      Booking.where(program_id: program_id, date: date, status: 'confirmed').first
    end
  end

  private

  def preceding_bookings
    @preceding_bookings ||= begin
      sessions = @bookings.map { |booking| [booking.program_id, previous_session_date(booking)] }.uniq
      found = confirmed_on(sessions).index_by { |booking| [booking.program_id, booking.date] }
      sessions.index_with { |session| found[session] }
    end
  end

  def previous_session_date(booking)
    BookingNotificationTiming.new(booking, snapshot: self).previous_session_date
  end

  def confirmed_on(sessions)
    return [] if sessions.empty?

    Booking.where(status: 'confirmed').any_of(*sessions.map { |program_id, date| { program_id:, date: } }).to_a
  end
end
