# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Google Calendar connections', :aggregate_failures, :database, type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:program) { create_program }
  let(:organizer) { create_user }
  let(:calendar_id) { 'synthetic-calendar@example.test' }
  let(:client) { instance_double(Google::Apis::CalendarV3::CalendarService) }
  let(:auth) do
    instance_double(Google::Auth::UserRefreshCredentials, :code= => nil, fetch_access_token!: {},
                                                          refresh_token: 'synthetic-refresh-token',
                                                          granted_scopes: GoogleCalendarConnection::SCOPES,
                                                          id_token: synthetic_id_token)
  end

  around do |example|
    names = %w[GOOGLE_CALENDAR_CLIENT_ID GOOGLE_CALENDAR_CLIENT_SECRET GOOGLE_CALENDAR_REDIRECT_URI]
    old = ENV.to_h.slice(*names)
    ENV.update(names.zip(['synthetic-id', 'synthetic-secret', 'http://localhost:3000/google_calendar/callback']).to_h)
    example.run
  ensure
    names.each { |name| old.key?(name) ? ENV[name] = old[name] : ENV.delete(name) }
  end

  before { grant_coordinator_access(program, organizer) }

  after do
    GoogleCalendarSync.where(program_id: program.id).delete_all
    clear_contacts('synthetic-account')
  end

  def authorize(contacts: '0')
    sign_in(organizer)
    post program_google_sync_path(program),
         params: { google_sync: { calendar_id: calendar_id, private_calendar: '1', sync_contacts: contacts } }
    Rack::Utils.parse_query(URI.parse(response.location).query)['state']
  end

  def synthetic_id_token
    "header.#{Base64.urlsafe_encode64({ sub: 'synthetic-account' }.to_json, padding: false)}.signature"
  end

  def mock_exchange(role: 'writer')
    allow(GoogleCalendarConnection).to receive_messages(credentials: auth, service: client)
    entry = Google::Apis::CalendarV3::CalendarListEntry.new(access_role: role)
    allow(client).to receive(:get_calendar_list).with(calendar_id).and_return(entry)
  end

  def response_connection
    connection = GoogleCalendarConnection.new(program: program, connected_by: organizer, calendar_id: calendar_id,
                                              granted_scopes: GoogleCalendarConnection::CALENDAR_SCOPES)
    connection.refresh_token = 'synthetic-refresh-token'
    track_record(connection.tap(&:save!))
  end

  # A connection whose contacts sync to the account, with one labeled contact to remove later.
  def contacts_connection(account)
    connection = response_connection
    connection.update!(google_account_id: account, granted_scopes: [GoogleCalendarConnection::CONTACTS_SCOPE])
    label = GoogleContactLabel.create!(google_account_id: account, program: program, kind: 'program')
    GoogleContact.create!(google_account_id: account, user_id: create_user.id, label_ids: [label.id])
    connection
  end

  def clear_contacts(account)
    [GoogleContact, GoogleContactLabel, GoogleContactCleanup].each do |model|
      model.where(google_account_id: account).delete_all
    end
  end

  def response_booking
    participant = create_user
    grant_participant_access(program, participant)
    track_booking(BookingMutation.new(program: program, user: participant)
                   .book(date: Date.current.next_occurring(:monday).iso8601))
  end

  # The calendar opens on the current month, and the next Monday can fall in the month after it.
  def booking_calendar_path(booking)
    calendar_program_path(program, month: booking.date.strftime('%Y-%m'))
  end

  def response_snapshot
    connection = response_connection
    booking = response_booking
    sync = GoogleCalendarSync.find(booking.id)
    sync.set(fingerprint: 'sent', rsvp_fingerprint: 'sent', rsvp_booking_id: booking.id,
             rsvp_calendar_id: calendar_id, rsvp_status: 'declined', rsvp_checked_at: Time.current)
    [connection, booking, sync]
  end

  it 'shows separate one-word Google response labels to managers without changing booking labels' do
    _, booking, sync = response_snapshot
    sign_in(organizer)
    { 'needsAction' => 'Pending', 'accepted' => 'Accepted', 'tentative' => 'Tentative',
      'declined' => 'Declined' }.each do |status, label|
      sync.set(rsvp_status: status)
      get booking_calendar_path(booking)
      cell = response.parsed_body.at_css("[data-date=\"#{booking.date.iso8601}\"]")
      expect(cell.at_css('.google-calendar-rsvp .status-label').text).to eq(label)
      expect(cell.css('.status-label').map(&:text)).to eq(['Booked', label])
      expect(cell.at_css('.google-calendar-rsvp .status-label')['title']).to include('last checked')
    end
    get history_program_path(program)
    expect(response.parsed_body.at_css('.google-calendar-rsvp .status-label').text).to eq('Declined')
    get edit_program_organizer_booking_path(program, booking)
    expect(response.parsed_body.at_css('.google-calendar-rsvp .status-label').text).to eq('Declined')
    expect(booking.reload.display_status).to eq('Booked')
  end

  it 'places Google responses inline beside booking badges without a visible prefix' do
    _, booking, = response_snapshot
    sign_in(organizer)
    [booking_calendar_path(booking), history_program_path(program),
     program_participants_path(program), edit_program_organizer_booking_path(program, booking)].each do |path|
      get path
      rsvp = response.parsed_body.at_css('span.google-calendar-rsvp')
      expect(rsvp.text.strip).to eq('Declined')
      expect(rsvp.previous_element.text).to eq('Booked')
      expect(rsvp.at_css('.status-label')['aria-label']).to include('Google RSVP')
    end
  end

  it 'keeps Google responses out of public and participant views' do
    _, booking, = response_snapshot
    [nil, booking.user, create_user].each do |viewer|
      sign_in(viewer) if viewer
      get booking_calendar_path(booking)
      expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
    end

    sign_in(booking.user)
    get history_program_path(program)
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
  end

  it 'uses fresh dashboard management permissions on each request' do
    _, booking, = response_snapshot
    user = booking.user
    grant_coordinator_access(program, user)
    sign_in(user)
    get bookings_profile_path
    expect(response.parsed_body.at_css('.google-calendar-rsvp .status-label').text).to eq('Declined')
    program.memberships.find_by(user_id: user.id).revoke_coordinator_access
    get bookings_profile_path
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
  end

  it 'rechecks connection authority for batched administrator booking views on every request' do
    _, booking, = response_snapshot
    sign_in(create_user(roles: ['system_admin']))
    get bookings_admin_user_path(booking.user)
    expect(response.parsed_body.at_css('.google-calendar-rsvp .status-label').text).to eq('Declined')
    program.memberships.coordinators.first.revoke_coordinator_access
    get bookings_admin_user_path(booking.user)
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
  end

  it 'hides responses belonging to an old payload or booking and disconnected or unauthorized calendars' do
    connection, booking, sync = response_snapshot
    sign_in(create_user(roles: ['system_admin']))
    sync.set(rsvp_fingerprint: 'old-payload')
    get booking_calendar_path(booking)
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
    sync.set(rsvp_fingerprint: 'sent', rsvp_booking_id: BSON::ObjectId.new)
    get booking_calendar_path(booking)
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
    sync.set(rsvp_booking_id: booking.id)
    connection.update!(enabled: false)
    get booking_calendar_path(booking)
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
    connection.update!(enabled: true)
    program.memberships.coordinators.first.pull(roles: 'program_coordinator')
    get booking_calendar_path(booking)
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
  end

  it 'restricts connection settings to the program managers' do
    get program_google_sync_path(program)
    expect(response).to redirect_to(new_session_path)
    sign_in(create_user)
    get program_google_sync_path(program)
    expect(response).to have_http_status(:not_found)
    sign_in(organizer)
    get program_google_sync_path(program)
    expect(response.parsed_body.at_css('h1').text).to eq('Google Sync')
    expect(response.parsed_body.at_css('[name="google_sync[private_calendar]"][type="checkbox"]')['required'])
      .to be_present
    expect(response.parsed_body.css('main input[type="submit"], main button').map { it['value'] || it.text })
      .to eq(['Connect'])
  end

  it 'shows a short unavailable Google Sync message to managers and administrators' do
    ENV.delete('GOOGLE_CALENDAR_CLIENT_ID')
    [organizer, create_user(roles: ['system_admin'])].each do |viewer|
      sign_in(viewer)
      get program_google_sync_path(program)
      expect(response.parsed_body.css('main > p').map(&:text)).to eq(['Google Sync is not available.'])
      expect(response.parsed_body.at_css('[name="google_sync[calendar_id]"]')).to be_nil
    end
  end

  it 'requires explicit private-calendar confirmation before redirecting to Google' do
    sign_in(organizer)
    post program_google_sync_path(program), params: { google_sync: { calendar_id: calendar_id } }
    expect(response).to redirect_to(program_google_sync_path(program))
    expect(GoogleCalendarConnection.count).to eq(0)
  end

  it 'connects with encrypted credentials, queues existing bookings, and rejects callback replay' do
    participant = create_user
    grant_participant_access(program, participant)
    track_booking(BookingMutation.new(program: program,
                                      user: participant).book(date: Date.current.next_occurring(:monday).iso8601))
    state = authorize
    mock_exchange
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    connection = track_record(GoogleCalendarConnection.find_by(program_id: program.id))
    expect(connection.encrypted_refresh_token).not_to include('synthetic-refresh-token')
    expect(connection).to have_attributes(calendar_id: calendar_id, connected_by_id: organizer.id)
    allow(GoogleCalendarConnection).to receive(:credentials).and_call_original
    allow(GoogleCalendarConnection).to receive(:service).and_call_original
    expect(connection.reload.service.authorization.refresh_token).to eq('synthetic-refresh-token')
    expect(GoogleCalendarSync.where(program_id: program.id).count).to eq(1)
    expect(response).to redirect_to(program_google_sync_path(program))
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(response).to have_http_status(:forbidden)
  end

  it 'rejects tampered state without contacting Google' do
    authorize
    allow(GoogleCalendarConnection).to receive(:service)
    get google_calendar_callback_path, params: { state: 'wrong', code: 'synthetic-code' }
    expect(response).to have_http_status(:forbidden)
    expect(GoogleCalendarConnection.count).to eq(0)
    expect(GoogleCalendarConnection).not_to have_received(:service)
  end

  it 'rechecks management permission and rejects read-only Google calendars' do
    state = authorize
    mock_exchange(role: 'reader')
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(response).to redirect_to(program_google_sync_path(program))
    expect(GoogleCalendarConnection.count).to eq(0)
  end

  it 'rechecks management permission when authorization returns' do
    state = authorize
    program.memberships.coordinators.first.pull(roles: 'program_coordinator')
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(response).to have_http_status(:not_found)
  end

  it 'shows a badge per kind of pending change and one In Sync badge once nothing is pending' do
    connection = response_connection
    connection.update!(google_account_id: 'synthetic-account', sync_contacts: true)
    sync = GoogleCalendarSync.find(response_booking.id)
    GoogleContact.enqueue('synthetic-account', create_user.id)
    sign_in(organizer)
    badges = lambda do
      get program_google_sync_path(program)
      response.parsed_body.css('.google-sync-status .status-label').map { [it.text, it['class'].split.last] }
    end
    expect(badges.call).to eq([['1 Booking Syncing', 'status-label-warning'],
                               ['1 Contact Syncing', 'status-label-warning']])
    sync.set(due_at: nil)
    GoogleContact.where(google_account_id: 'synthetic-account').set(due_at: nil)
    expect(badges.call).to eq([['✓ In Sync', 'status-label-success']])
  end

  it 'lets managers turn calendar sync off and back on' do
    connection, booking, sync = response_snapshot
    sync.set(due_at: nil)
    sign_in(organizer)
    get program_google_sync_path(program)
    expect(response.parsed_body.at_css('[name="google_sync[sync_calendar]"][type="checkbox"]')['checked'])
      .to be_present
    patch program_google_sync_path(program), params: { google_sync: { sync_calendar: '0' } }
    expect(flash[:notice]).to include('Calendar sync turned off')
    expect(connection.reload.sync_calendar).to be(false)
    expect(sync.reload.due_at).to be_present
    sync.set(due_at: nil, fingerprint: nil)
    get program_google_sync_path(program)
    expect(response.parsed_body.at_css('[name="google_sync[sync_calendar]"][type="checkbox"]')['checked']).to be_nil
    expect(response.parsed_body.at_css('.google-calendar-rsvp')).to be_nil
    patch program_google_sync_path(program), params: { google_sync: { sync_calendar: '1' } }
    expect(connection.reload.sync_calendar).to be(true)
    expect(GoogleCalendarSync.find(booking.id).due_at).to be_present
  end

  it 'restricts sync options to managers of a connected program' do
    connection = response_connection
    sign_in(create_user)
    patch program_google_sync_path(program), params: { google_sync: { sync_calendar: '0' } }
    expect(response).to have_http_status(:not_found)
    connection.update!(enabled: false)
    sign_in(organizer)
    patch program_google_sync_path(program), params: { google_sync: { sync_calendar: '0' } }
    expect(flash[:alert]).to eq('Connect a Google Calendar first.')
    expect(connection.reload.sync_calendar).to be(true)
  end

  it 'refuses a grant without calendar permission' do
    state = authorize
    mock_exchange
    allow(auth).to receive(:granted_scopes).and_return([GoogleCalendarConnection::OPENID_SCOPE])
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(flash[:alert]).to include('Google authorization failed')
    expect(GoogleCalendarConnection.count).to eq(0)
  end

  it 'asks Google for contacts permission and refuses a contacts sync grant without it' do
    state = authorize(contacts: '1')
    query = Rack::Utils.parse_query(URI.parse(response.location).query)
    expect(query['scope'].split).to match_array(GoogleCalendarConnection::SCOPES)
    mock_exchange
    allow(auth).to receive(:granted_scopes)
      .and_return(GoogleCalendarConnection::SCOPES - [GoogleCalendarConnection::CONTACTS_SCOPE])
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(flash[:alert]).to include('Google authorization failed')
    expect(GoogleCalendarConnection.count).to eq(0)
  end

  it 'stores the account that granted contacts permission and queues the roster' do
    participant = create_user
    grant_participant_access(program, participant)
    state = authorize(contacts: '1')
    mock_exchange
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    connection = track_record(GoogleCalendarConnection.find_by(program_id: program.id))
    expect(connection).to have_attributes(sync_contacts: true, google_account_id: 'synthetic-account',
                                          contacts_access?: true)
    expect(GoogleContact.where(google_account_id: 'synthetic-account').pluck(:user_id)).to eq([participant.id])
  end

  it 'asks Google for contacts permission when contacts sync is turned on without it' do
    connection = response_connection
    sign_in(organizer)
    patch program_google_sync_path(program),
          params: { google_sync: { sync_calendar: '0', sync_contacts: '1' } }
    expect(Rack::Utils.parse_query(URI.parse(response.location).query)['scope'])
      .to include(GoogleCalendarConnection::CONTACTS_SCOPE)
    expect(connection.reload).to have_attributes(sync_calendar: false, sync_contacts: false)
  end

  it 'turns contacts sync on and off when permission was granted' do
    connection = response_connection
    connection.update!(google_account_id: 'synthetic-account', granted_scopes: GoogleCalendarConnection::SCOPES)
    participant = create_user
    grant_participant_access(program, participant)
    sign_in(organizer)
    patch program_google_sync_path(program), params: { google_sync: { sync_calendar: '1', sync_contacts: '1' } }
    expect(flash[:notice]).to include('Contacts sync is on')
    expect(GoogleContact.where(google_account_id: 'synthetic-account').pluck(:user_id)).to include(participant.id)
    get program_google_sync_path(program)
    expect(response.parsed_body.css('[name="google_sync[sync_contacts]"][type="checkbox"]').sole['checked'])
      .to be_present
    patch program_google_sync_path(program), params: { google_sync: { sync_calendar: '1', sync_contacts: '0' } }
    expect(flash[:notice]).to include('Contacts sync is off')
    expect(connection.reload.sync_contacts).to be(false)
  end

  it 'shows a connected program one set of options with its actions in one row' do
    response_connection
    sign_in(organizer)
    get program_google_sync_path(program)
    page = response.parsed_body
    expect(page.css('[name="google_sync[sync_contacts]"][type="checkbox"]').size).to eq(1)
    expect(page.at_css('input[type="text"][name="google_sync[calendar_id]"]')).to be_nil
    expect(page.css('.participant-actions button').map { it.text.strip }).to eq(%w[Save Reconnect Disconnect])
  end

  it 'reconnects the same calendar with its current contacts setting' do
    response_connection.update!(sync_contacts: true)
    sign_in(organizer)
    get program_google_sync_path(program)
    form = response.parsed_body.css('form').find { it.at_css('button')&.text&.strip == 'Reconnect' }
    fields = form.css('input[type="hidden"]').to_h { [it['name'], it['value']] }
    expect(fields).to include('google_sync[calendar_id]' => calendar_id, 'google_sync[sync_contacts]' => '1')
    post form['action'], params: fields
    expect(Rack::Utils.parse_query(URI.parse(response.location).query)['scope'].split)
      .to match_array(GoogleCalendarConnection::SCOPES)
  end

  it 'clears stored credentials on disconnect without deleting external events' do
    connection = GoogleCalendarConnection.new(program: program, connected_by: organizer, calendar_id: calendar_id,
                                              granted_scopes: GoogleCalendarConnection::CALENDAR_SCOPES)
    connection.refresh_token = 'synthetic-refresh-token'
    track_record(connection.tap(&:save!))
    sign_in(organizer)
    delete program_google_sync_path(program)
    expect(connection.reload).to have_attributes(enabled: false, encrypted_refresh_token: nil)
    expect(response).to redirect_to(program_google_sync_path(program))
  end

  it 'keeps a copy of the credentials to remove contacts after disconnect' do
    contacts_connection('old-account')
    sign_in(organizer)
    delete program_google_sync_path(program)
    expect(GoogleContactCleanup.find_by(google_account_id: 'old-account').encrypted_refresh_token).to be_present
    expect(GoogleContact.find_by(google_account_id: 'old-account').due_at).to be_present
  ensure
    clear_contacts('old-account')
  end

  it 'removes contacts from the previous account when a different account connects' do
    contacts_connection('old-account')
    state = authorize
    mock_exchange
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(GoogleCalendarConnection.find_by(program_id: program.id).google_account_id).to eq('synthetic-account')
    expect(GoogleContactCleanup.where(google_account_id: 'old-account')).to exist
  ensure
    clear_contacts('old-account')
  end

  it 'rejects expired authorization without contacting Google' do
    state = authorize
    allow(GoogleCalendarConnection).to receive(:service)
    travel 11.minutes
    get google_calendar_callback_path, params: { state: state, code: 'synthetic-code' }
    expect(response).to have_http_status(:forbidden)
    expect(GoogleCalendarConnection).not_to have_received(:service)
  end
end
