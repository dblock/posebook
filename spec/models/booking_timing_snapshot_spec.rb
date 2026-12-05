# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BookingTimingSnapshot, :aggregate_failures, :database do
  include ActiveSupport::Testing::TimeHelpers

  around { |example| travel_to(Time.utc(2026, 11, 13, 15)) { example.run } }

  let(:participant) { create_user }

  def weekly_program(**attributes)
    create_program(time_zone: 'America/New_York', start_time: '18:30', end_time: '21:00', **attributes)
  end

  def book(program, date, user: participant)
    grant_participant_access(program, user)
    track_booking(BookingMutation.new(program: program, user: user).book(date: date))
  end

  def saved(program, date, ends_at, user: create_user)
    track_booking(Booking.create!(program: program, user: user, date: date, time_zone: 'America/New_York',
                                  starts_at: ends_at - 3.hours, ends_at: ends_at, scheduled_ends_at: ends_at))
  end

  def close(program, date)
    track_record(ProgramScheduleException.create!(program: program, date: date, mode: 'closed', reason: 'Holiday'))
  end

  def fresh_times(bookings)
    bookings.map { |booking| BookingNotificationTiming.new(booking).confirmation_opens_at }
  end

  it 'opens confirmation when fresh reads do across unbooked, closed, extended, and calendar-day programs' do
    closed = weekly_program
    close(closed, '2026-11-16')
    extended = weekly_program
    saved(extended, '2026-11-16', Time.utc(2026, 11, 17, 4))
    dated = weekly_program(notification_settings: { 'confirmation_request' => {
                             'timing' => 'days_before', 'days_before' => 7, 'time' => '12:00'
                           } })
    bookings = [weekly_program, closed, extended, dated].map { |program| book(program, '2026-11-23') }
    expected = fresh_times(bookings)
    described_class.preload(bookings)
    expect(bookings.map { |booking| booking.timing_snapshot.confirmation_opens_at(booking) }).to eq(expected)
    expect(expected).to eq([Time.utc(2026, 11, 17, 2), Time.utc(2026, 11, 10, 2), Time.utc(2026, 11, 17, 4),
                            Time.utc(2026, 11, 16, 17)])
    expect(bookings.map(&:confirmation_opens_on).map(&:iso8601))
      .to eq(%w[2026-11-16 2026-11-09 2026-11-16 2026-11-16])
    travel_to Time.utc(2026, 11, 16, 18)
    expect(bookings.map(&:confirmation_open?)).to eq([false, true, false, true])
  end

  it 'reads a saved end before a session whose scheduled end falls in a daylight-saving gap' do
    program = create_program(time_zone: 'America/New_York', start_time: '00:30', end_time: '02:30',
                             available_weekdays: %w[0 1 2 3 4 5 6])
    saved(program, '2027-03-13', Time.utc(2027, 3, 13, 9))
    booking = saved(program, '2027-03-15', Time.utc(2027, 3, 15, 6, 30), user: participant)
    expected = fresh_times([booking])
    described_class.preload([booking])
    expect(booking.timing_snapshot.confirmation_opens_at(booking)).to eq(expected.first)
    expect(expected).to eq([Time.utc(2027, 3, 13, 9)])
  end

  it 'keeps one answer for the page that loaded it while mutations read fresh schedule changes' do
    program = weekly_program
    booking = book(program, '2026-11-23')
    travel_to Time.utc(2026, 11, 16, 18)
    described_class.preload([booking])
    expect(booking.confirmation_open?).to be(false)
    close(program, '2026-11-16')
    expect(booking.confirmation_open?).to be(false)
    expect(Booking.find(booking.id).confirmation_open?).to be(true)
    AttendanceMutation.new(program: program, user: participant).confirm(booking.id, version: booking.lock_version)
    expect(booking.reload.attendance_confirmed?).to be(true)
  end

  it 'reads nothing for a page without bookings' do
    expect(described_class.preload([])).to eq([])
  end
end
