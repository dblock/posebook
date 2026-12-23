# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Booking schedules', :aggregate_failures, :database, type: :request do
  include ActiveSupport::Testing::TimeHelpers

  around { |example| travel_to(Time.utc(2026, 11, 13, 15)) { example.run } }

  let(:program) { create_program }

  def save_day(**attributes)
    patch program_schedule_path(program), params: {
      schedule: { date: '2026-11-16', mode: 'open', start_time: '19:30', reason: 'Later start.' }.merge(attributes)
    }
    program.schedule_exceptions.each { |exception| track_record(exception) }
  end

  it 'lets an assigned coordinator manage exceptions and regular session settings' do
    organizer = create_user
    grant_coordinator_access(program, organizer)
    sign_in(organizer)
    get program_schedule_path(program, date: '2026-11-16')
    expect(response.body).to include('Program Schedule', 'Save Schedule')
    save_day
    expect(response).to redirect_to(calendar_program_path(program, month: '2026-11'))
    expect(program.schedule_exceptions.first.history_tracks.last.modifier_id).to eq(organizer.id)
    patch program_path(program), params: { program: { start_time: '20:30' } }
    expect(response).to redirect_to(program_path(program))
    expect(program.reload.start_time).to eq('20:30')
  end

  it 'does not expose schedule controls or allow writes by participants or organizers from another program' do
    user = create_user
    grant_participant_access(program, user)
    grant_coordinator_access(create_program, user)
    sign_in(user)
    get calendar_program_path(program)
    expect(response.body).not_to include('Manage Schedule', 'Edit Day')
    get program_schedule_path(program)
    expect(response).to have_http_status(:not_found)
    save_day
    expect(response).to have_http_status(:not_found)
    expect(program.schedule_exceptions).to be_empty
  end

  it 'renders calendar times, one-off openings, holiday reasons, and manager edit links' do
    sign_in(create_user(roles: ['system_admin']))
    save_day(date: '2026-11-17', start_time: '14:00', reason: 'Extra booking.')
    save_day(date: '2026-11-23', mode: 'closed', reason: 'Holiday closure.')
    get calendar_program_path(program)
    expect(response.parsed_body.at_css('[data-date="2026-11-16"]').text).to include('9:00 AM')
    expect(response.parsed_body.at_css('[data-date="2026-11-17"]').text).to include('2:00 PM', 'Extra booking.')
    expect(response.parsed_body.at_css('[data-date="2026-11-23"]').text).to include('Blocked', 'Holiday closure.')
    expect(response.body).to include('Manage Schedule', 'Edit Day')
  end

  it 'shows restored schedules with one word in the badge and explanations outside it' do
    sign_in(create_user(roles: ['system_admin']))
    save_day(mode: 'regular')
    get exceptions_program_schedule_path(program)
    expect(response.parsed_body.css('.status-label').map(&:text)).to eq(['Regular'])
    expect(response.parsed_body.text).to include('schedule restored', 'Later start.')
  end

  it 'deletes an exception from the list and keeps the deletion in audit history' do
    admin = create_user(roles: ['system_admin'])
    sign_in(admin)
    save_day(date: '2026-11-17')
    exception = program.schedule_exceptions.first
    get exceptions_program_schedule_path(program)
    expect(response.parsed_body.at_css('[aria-label="Delete exception on 2026-11-17"]')).to be_present
    delete program_schedule_path(program, date: '2026-11-17')
    expect(response).to redirect_to(exceptions_program_schedule_path(program))
    expect(ProgramScheduleException.where(program_id: program.id)).to be_empty
    expect(exception.history_tracks.last).to have_attributes(action: 'destroy', modifier_id: admin.id)
    delete program_schedule_path(program, date: '2026-11-17')
    expect(response).to redirect_to(exceptions_program_schedule_path(program))
    expect(flash[:alert]).to eq('No upcoming exception on that date.')
  end

  it 'does not let participants delete exceptions' do
    sign_in(create_user(roles: ['system_admin']))
    save_day
    participant = create_user
    grant_participant_access(program, participant)
    sign_in(participant)
    delete program_schedule_path(program, date: '2026-11-16')
    expect(response).to have_http_status(:not_found)
    expect(program.schedule_exceptions.count).to eq(1)
  end

  it 'shows a claim conflict when deleting and keeps the exception' do
    participant = create_user
    grant_participant_access(program, participant)
    sign_in(create_user(roles: ['system_admin']))
    save_day(date: '2026-11-17')
    booking = track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-17'))
    BookingClaim.where(booking_id: booking.id).delete_all
    delete program_schedule_path(program, date: '2026-11-17')
    expect(response).to redirect_to(exceptions_program_schedule_path(program))
    expect(flash[:alert]).to eq(program.message('bookings.conflict'))
    expect(program.schedule_exceptions.count).to eq(1)
    expect(booking.reload.status).to eq('confirmed')
  end

  it 'shows form errors without persisting malformed dates or missing reasons' do
    sign_in(create_user(roles: ['system_admin']))
    save_day(reason: ' ')
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('Explanation', 'blank')
    save_day(date: '')
    expect(response).to have_http_status(:unprocessable_content)
    save_day(date: 'not-a-date')
    expect(response).to have_http_status(:unprocessable_content)
    expect(program.schedule_exceptions).to be_empty
  end

  it 'renders a claim conflict and rolls back closure, booking changes, revisions, and audit history' do
    participant = create_user
    grant_participant_access(program, participant)
    booking = track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-16'))
    revision = program.reload.schedule_revision
    BookingClaim.where(booking_id: booking.id).delete_all
    sign_in(create_user(roles: ['system_admin']))
    expect { save_day(mode: 'closed') }.not_to change(HistoryTracker, :count)
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.text).to include(program.message('bookings.conflict'))
    expect(program.schedule_exceptions).to be_empty
    expect(program.reload.schedule_revision).to eq(revision)
    expect(booking.reload).to have_attributes(status: 'confirmed', reason: nil, lock_version: 0)
  end

  it 'edits the default start time through session settings and displays the saved time' do
    sign_in(create_user(roles: ['system_admin']))
    patch program_path(program), params: { program: { start_time: '19:15' } }
    expect(response).to redirect_to(program_path(program))
    follow_redirect!
    expect(response.body).to include('7:15 PM')
    patch program_path(program), params: { program: { start_time: 'invalid' } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(program.reload.start_time).to eq('19:15')
  end

  it 'displays regular and dated overnight duration, and permits clearing the dated end time' do
    sign_in(create_user(roles: ['system_admin']))
    patch program_path(program), params: { program: { start_time: '23:00', end_time: '01:30' } }
    expect(response).to redirect_to(program_path(program))
    get calendar_program_path(program)
    expect(response.body).to include('11:00 PM - 1:30 AM next day (2 hours 30 min)')
    expect(response.parsed_body.at_css('[data-date="2026-11-16"]').text)
      .to include('11:00 PM - 1:30 AM next day (2 hours 30 min)')
    save_day(start_time: '22:00', end_time: '00:00')
    get calendar_program_path(program)
    expect(response.parsed_body.at_css('[data-date="2026-11-16"]').text)
      .to include('10:00 PM - 12:00 AM next day (2 hours)')
    save_day(start_time: '22:00', end_time: '')
    get calendar_program_path(program)
    expect(response.parsed_body.at_css('[data-date="2026-11-16"]').text).to include('10:00 PM')
    expect(response.parsed_body.at_css('[data-date="2026-11-16"]').text).not_to include('hours')
  end
end
