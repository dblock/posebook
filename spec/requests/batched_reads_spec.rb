# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Batched reads', :aggregate_failures, :database, type: :request do
  include ActiveSupport::Testing::TimeHelpers

  around { |example| travel_to(Time.utc(2026, 11, 13, 15)) { example.run } }

  let(:participant) { create_user(gender: 'female') }

  it 'signs out a revoked ordinary session on a public page and rechecks the next request' do
    sign_in(participant)
    participant.update!(session_version: SecureRandom.hex(16))
    get about_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include(participant.email, 'Sign Out')
    sign_in(participant)
    get profile_path
    expect(response.body).to include(participant.email)
  end

  it 'rejects revoked remembered credentials and removes the invalid cookie' do
    post session_path, params: { email: participant.email, password: DatabaseHelpers::TEST_PASSWORD, remember_me: '1' }
    participant.update!(session_version: SecureRandom.hex(16))
    get about_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include('Sign Out')
    expect(cookies['_posebook_remember_me']).to be_blank
    get profile_path
    expect(response).to redirect_to(new_session_path)
  end

  it 'shows the booked participant for upcoming sessions without exposing private identity' do
    program = create_program
    participant.update!(display_name: 'Public Model')
    grant_participant_access(program, participant)
    track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-16'))
    get program_path(program)
    expect(response.parsed_body.css('.booked-participant').map(&:text)).to eq(['Public Model', 'Public Model'])
    expect(response.body).not_to include(participant.email)
  end

  it 'still finds the next booked session outside a calendar starting at a future booking window' do
    program = create_program
    participant.update!(display_name: 'Earlier Model')
    grant_participant_access(program, participant)
    track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-16'))
    program.update!(first_bookable_date: Date.new(2027, 1, 1))
    get program_path(program)
    expect(response.parsed_body.at_css('.next-session').text).to include('Earlier Model', 'Next Mon')
    expect(response.body).to include('January 2027')
  end

  it 'finds the current participant booking among bookings by other participants' do
    program = create_program(available_weekdays: %w[0 1 2 3 4 5 6])
    grant_participant_access(program, participant)
    booking = track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-16'))
    3.times do |index|
      other = create_user
      grant_participant_access(program, other)
      track_booking(BookingMutation.new(program: program, user: other).book(date: "2026-11-#{17 + index}"))
    end

    expect(ProgramCalendar.new(program).current_booking(participant)).to eq(booking)
  end

  it 'checks calendar neighbors outside the displayed date range' do
    program = create_program(available_weekdays: %w[0 1 2 3 4 5 6], no_consecutive_genders: ['female'])
    grant_participant_access(program, participant)
    neighbor = create_user(gender: 'female')
    grant_participant_access(program, neighbor)
    track_booking(BookingMutation.new(program: program, user: neighbor).book(date: '2026-11-28'))
    sign_in(participant)
    get calendar_program_path(program, month: '2026-12')
    expect(response.parsed_body.at_css('[data-date="2026-11-29"]')['class']).to eq('blocked')
    expect(response.parsed_body.at_css('[data-date="2026-12-02"]')['class']).to eq('available')
    expect(response.body).not_to include(neighbor.email)
  end

  it 'loads only owned primary photos and retains fallback, explicit galleries and reload behavior' do
    venues = Array.new(4) { create_venue }
    first = venues.first(3).map { |venue| VenuePhoto.create!(venue: venue) }
    selected = VenuePhoto.create!(venue: venues.first, created_at: Time.current + 1)
    venues.first.update!(primary_photo_id: selected.id)
    venues[1].update!(primary_photo_id: selected.id)
    venues[2].update!(primary_photo_id: BSON::ObjectId.new)
    Venue.preload_primary_photos(venues)
    expect(venues.map { |venue| venue.primary_photo&.id }).to eq([selected.id, first[1].id, first[2].id, nil])
    expect(venues.first.primary_photo([first.first])).to eq(first.first)
    selected.destroy!
    expect(venues.first.reload.primary_photo).to eq(first.first)
  end

  it 'keeps organizer contact snapshots active, program-scoped and fresh between requests' do
    program = create_program
    grant_participant_access(program, participant)
    track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-16'))
    active = create_user
    inactive = create_user(active: false)
    foreign = create_user
    [active, inactive].each { |user| grant_coordinator_access(program, user) }
    grant_coordinator_access(create_program, foreign)
    sign_in(participant)
    get bookings_profile_path
    expect(response.body).to include(active.email)
    expect(response.body).not_to include(inactive.email, foreign.email)
    grant_coordinator_access(program, foreign)
    get bookings_profile_path
    expect(response.body).to include(foreign.email)
  end

  it 'shows public preview photos without mixing owners, exposing private photos, or changing primary order' do
    venues = Array.new(4) { create_venue }
    photos = venues.map do |venue|
      public_photos = Array.new(2) { track_record(VenuePhoto.create!(venue: venue)) }
      track_record(VenuePhoto.create!(venue: venue, public: false))
      venue.update!(primary_photo_id: public_photos.last.id)
      public_photos.reverse
    end
    sign_in(create_user(roles: ['system_admin']))
    get venues_path
    venues.zip(photos).each do |venue, series|
      card = response.parsed_body.at_css(".venue-card a[href='#{venue_path(venue)}']").ancestors('.venue-card').first
      expect(card.css('[data-photo-preview]').pluck('href')).to eq(series.map { |photo|
        venue_photo_path(venue, photo)
      })
    end
  end

  it 'falls back to venue photo series when programs have no photos of their own' do
    venue = create_venue
    photo = track_record(VenuePhoto.create!(venue: venue))
    programs = Array.new(4) { create_program(venue: venue) }
    Program.preload_primary_photos(programs, series: true)
    ids = programs.map { |program| program.venue.public_photo_ids }
    expect(ids).to all(eq([photo.id]))
  end

  it 'refreshes preview IDs on owner reload and after a primary preference changes' do
    venue = create_venue
    photo = track_record(VenuePhoto.create!(venue: venue))
    Venue.preload_primary_photos([venue], series: true)
    next_photo = track_record(VenuePhoto.create!(venue: venue))
    venue.primary_photo_id = photo.id
    expect(venue.public_photo_ids).to eq([photo.id, next_photo.id])
    photo.update!(public: false)
    expect(venue.reload.public_photo_ids).to eq([next_photo.id])
  end

  it 'shows booked participant display overrides across public programs' do
    programs = Array.new(10) { create_program }
    programs.each_with_index do |program, index|
      grant_participant_access(program, participant).update!(display_name_override: "Program Model #{index}")
      track_booking(BookingMutation.new(program: program, user: participant).book(date: '2026-11-16'))
    end
    get root_path
    expect(response.body).to include('Program Model 0', 'Program Model 9')
  end

  it 'applies schedule exceptions with scoped closures, overnight openings and fresh requests' do
    create_user
    programs = Array.new(10) { create_program }
    closure = track_record(ProgramScheduleException.create!(program: programs.first, date: '2026-11-16',
                                                            mode: 'closed', reason: 'Closed.'))
    track_record(ProgramScheduleException.create!(program: programs.last, date: '2026-11-17', mode: 'open',
                                                  start_time: '23:00', end_time: '01:00', reason: 'Extra session.'))
    get root_path
    rows = response.parsed_body.css('.upcoming-sessions tbody tr')
    opening = rows.find { |row| row.text.include?(programs.last.name) && row.text.include?('Next Tue') }
    expect(rows.find { |row| row.text.include?(programs.first.name) }.text).to include('Nov 23')
    expect(opening.text).to include('11:00 PM', 'next day')
    closure.update!(mode: 'regular')
    get root_path
    first = response.parsed_body.css('.upcoming-sessions tbody tr')
                    .find { |row| row.text.include?(programs.first.name) }
    expect(first.text).to include('Next Mon')
  end

  it 'retains the local calendar window and later exceptions across a server month boundary' do
    program = create_program(time_zone: 'America/New_York')
    %w[2026-11-16 2026-12-07].each do |date|
      track_record(ProgramScheduleException.create!(program: program, date: date, mode: 'closed', reason: 'Closed.'))
    end
    travel_to Time.utc(2026, 12, 1, 1)
    calendar = UpcomingSessions.new(Program.where(id: program.id)).first.calendar
    expect(calendar.schedule.exceptions.keys).to contain_exactly(Date.new(2026, 11, 16), Date.new(2026, 12, 7))
    expect(calendar.session_on?(Date.new(2026, 12, 7))).to be(false)
  end

  it 'reads binary photo chunks in order across cursor batches' do
    payload = "\x00\xffbinary".b * 1152
    file = track_record(ProfilePhoto.storage.file_model.create!(filename: 'photo.webp', chunkSize: 1024,
                                                                length: payload.bytesize))
    9.times do |index|
      file.chunks.create!(n: index, data: BSON::Binary.new(payload.byteslice(index * 1024, 1024)))
    end
    photo = ProfilePhoto.new(image_id: file.id)
    expect(photo.bytes).to eq(payload)
  end

  it 'retains inactive participant programs only when booked or managed and refreshes visibility' do
    program = create_program(name: 'Public Mondays')
    grant_participant_access(program, participant)
    booked = create_program(name: 'Booked Mondays')
    grant_participant_access(booked, participant)
    track_booking(BookingMutation.new(program: booked, user: participant).book(date: '2026-11-16'))
    booked.update!(active: false)
    managed = create_program(name: 'Managed Mondays', active: false)
    grant_participant_access(managed, participant)
    grant_coordinator_access(managed, participant)
    grant_participant_access(create_program(name: 'Hidden Mondays', active: false), participant)
    expect(ParticipantDashboard.new(participant).participating_programs.map(&:name))
      .to eq(['Booked Mondays', 'Managed Mondays', 'Public Mondays'])
    program.update!(active: false)
    expect(ParticipantDashboard.new(participant).participating_programs.map(&:name))
      .to eq(['Booked Mondays', 'Managed Mondays'])
  end
end
