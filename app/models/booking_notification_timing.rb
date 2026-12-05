# frozen_string_literal: true

class BookingNotificationTiming
  # Pages pass a BookingTimingSnapshot to share reads across bookings; without one every read is fresh.
  def initialize(booking, snapshot: nil)
    @booking = booking
    @program = booking.program
    @snapshot = snapshot
  end

  def due_at(kind)
    setting = BookingNotificationSetting.for(@program, kind, defaults: notification_defaults)
    return previous_session_end if setting.timing == 'previous_session_end'

    local_checkpoint(@booking.date - setting.days_before, setting.time)
  end

  def confirmation_opens_at
    due_at('confirmation_request')
  end

  def fresh?(kind, due)
    return false if kind != 'confirmation_request' && due < @booking.created_at

    [due, @booking.created_at].max.in_time_zone(@booking.time_zone).to_date ==
      Time.current.in_time_zone(@booking.time_zone).to_date
  end

  # The latest date before the booking on which the program meets.
  def previous_session_date
    date = @booking.date - 1
    date -= 1 until scheduled?(date)
    date
  end

  private

  def notification_defaults
    @snapshot ? @snapshot.notification_defaults : NotificationDefaults.current.notification_settings
  end

  def previous_session_end
    date = @booking.date - 1
    loop do
      ending = session_end(date)
      return ending if ending

      date -= 1
    end
  end

  def schedule
    @schedule ||= begin
      source = @program.dup
      source.id = @program.id
      source.time_zone = @booking.time_zone
      ProgramSchedule.new(source, from: nil, exceptions: schedule_exceptions)
    end
  end

  def schedule_exceptions
    return @snapshot.schedule_exceptions(@program.id) if @snapshot

    ProgramScheduleException.where(program_id: @program.id).to_a
  end

  def scheduled?(date)
    schedule.starts_at(date).present?
  rescue ArgumentError
    false
  end

  def session_end(date)
    return unless schedule.starts_at(date)

    confirmed_booking(date)&.ends_at || schedule.ends_at(date, time_zone: @booking.time_zone) ||
      (date + 1).in_time_zone(@booking.time_zone).utc
  rescue ArgumentError
    nil
  end

  def confirmed_booking(date)
    return @snapshot.confirmed_booking(@program.id, date) if @snapshot

    Booking.where(program_id: @program.id, date: date, status: 'confirmed').first
  end

  def local_checkpoint(date, clock)
    ProgramSchedule.local_start(date, clock, @booking.time_zone)
  rescue ArgumentError
    # Advance a configured clock through the spring-forward gap.
    hour, minute = clock.split(':').map(&:to_i)
    Time.find_zone!(@booking.time_zone).local(date.year, date.month, date.day, hour, minute).utc
  end
end
