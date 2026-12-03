# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'GraphQL API', :aggregate_failures, :database, type: :request do
  let(:coordinator) { create_user(instagram_handle: 'coordinator') }
  let(:program) { create_program(name: 'Alpha') }
  let(:participant) { create_user(instagram_handle: 'hidden', instagram_tagging_allowed: false) }
  let(:token) { track_record(ApiToken.create!(user: coordinator, name: 'Assistant')) }

  before do
    grant_coordinator_access(program, coordinator)
    grant_participant_access(program, participant)
  end

  def query(text, **variables)
    post '/graphql', params: { query: text, variables: variables.to_json },
                     headers: { 'Authorization' => "Bearer #{token.secret}" }
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['errors']).to be_nil
    response.parsed_body['data']
  end

  def booking(ends_at, **attributes)
    track_booking(Booking.create!({ program:, user: participant, date: ends_at.to_date, time_zone: 'UTC',
                                    starts_at: ends_at - 3.hours, ends_at: }.merge(attributes)))
  end

  it 'requires a valid token and never accepts a browser session' do
    sign_in(coordinator)
    post '/graphql', params: { query: '{ viewer { id } }' }
    expect(response).to have_http_status(:unauthorized)
    expect(response.headers['WWW-Authenticate']).to eq('Bearer realm="Posebook"')
    post '/graphql', params: { query: '{ viewer { id } }' }, headers: { 'Authorization' => 'Bearer posebook_wrong' }
    expect(response).to have_http_status(:unauthorized)
    token.secret.then { coordinator.update!(session_version: SecureRandom.hex(16)) }
    post '/graphql', params: { query: '{ viewer { id } }' }, headers: { 'Authorization' => "Bearer #{token.secret}" }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'serves your own account settings and only public details of others' do
    data = query(<<~GRAPHQL, id: participant.id.to_s)
      query($id: ID!) {
        viewer { id roles pendingEmail instagramHandle bookingRemindersEnabled }
        user(id: $id) { name email phone roles bookingRemindersEnabled instagramHandle }
      }
    GRAPHQL
    expect(data['viewer']).to include('id' => coordinator.id.to_s, 'roles' => [], 'instagramHandle' => 'coordinator',
                                      'bookingRemindersEnabled' => true)
    expect(data['user']).to eq('name' => participant.name, 'email' => participant.email, 'phone' => participant.phone,
                               'roles' => nil, 'bookingRemindersEnabled' => nil, 'instagramHandle' => nil)
  end

  it 'returns null for records outside the managed programs' do
    stranger = create_user
    other = create_program
    data = query(<<~GRAPHQL, user: stranger.id.to_s, program: other.slug, venue: other.venue.slug)
      query($user: ID!, $program: ID!, $venue: ID!) {
        user(id: $user) { id }
        program(id: $program) { id }
        venue(id: $venue) { id }
        missing: user(id: "nope") { id }
      }
    GRAPHQL
    expect(data).to eq('user' => nil, 'program' => nil, 'venue' => nil, 'missing' => nil)
  end

  it 'pages programs and venues with cursors' do
    second = create_program(name: 'Beta', venue: program.venue)
    grant_coordinator_access(second, coordinator)
    stub_const('CursorPage::PER_PAGE', 1)
    text = 'query($cursor: String) { programs(cursor: $cursor) { nodes { name venue { name } } nextCursor ' \
           'previousCursor } }'
    first = query(text)['programs']
    expect(first['nodes']).to eq([{ 'name' => 'Alpha', 'venue' => { 'name' => program.venue.name } }])
    expect(first['previousCursor']).to be_nil
    following = query(text, cursor: first['nextCursor'])['programs']
    expect(following['nodes'].pluck('name')).to eq(['Beta'])
    expect(following['nextCursor']).to be_nil
    expect(query('{ venues { nodes { slug } } }')['venues']['nodes']).to eq([{ 'slug' => program.venue.slug }])
    expect(query("{ program(id: \"#{second.slug}\") { name } }")['program']).to eq('name' => 'Beta')
  end

  it 'lists coordinated venues and the venues of directly coordinated programs' do
    coordinated = create_venue(name: 'Coordinated')
    grant_venue_access(coordinated, coordinator)
    create_program(name: 'Elsewhere', venue: create_venue(name: 'Unrelated'))
    get_venue = ->(slug) { query("{ venue(id: \"#{slug}\") { name } }")['venue'] }
    expect(query('{ venues { nodes { name } } }')['venues']['nodes'].pluck('name'))
      .to eq(['Coordinated', program.venue.name].sort)
    expect(get_venue.call(coordinated.slug)).to eq('name' => 'Coordinated')
    expect(get_venue.call(Venue.find_by(name: 'Unrelated').slug)).to be_nil
  end

  it "serves a program's memberships by role" do
    data = query(<<~GRAPHQL, id: program.id.to_s)
      query($id: ID!) {
        program(id: $id) {
          participants: memberships(role: "participant") { nodes { roles notes user { id } } }
          memberships { nodes { roles } }
        }
      }
    GRAPHQL
    expect(data['program']['participants']['nodes']).to eq([{ 'roles' => ['participant'], 'notes' => nil,
                                                              'user' => { 'id' => participant.id.to_s } }])
    expect(data['program']['memberships']['nodes'].pluck('roles')).to eq([['program_coordinator'], ['participant']])
  end

  it "filters and orders a program's bookings" do
    past = booking(2.days.ago, status: 'rescheduled', reason: 'Moved.')
    upcoming = booking(2.days.from_now, previous_booking: past)
    data = query(<<~GRAPHQL, id: program.id.to_s, now: Time.current.iso8601)['program']
      query($id: ID!, $now: ISO8601DateTime) {
        program(id: $id) {
          upcoming: bookings(status: "confirmed", endsAfter: $now) { nodes { id startsAt previousBooking { id } } }
          all: bookings(descending: true) { nodes { id status user { email } } }
        }
      }
    GRAPHQL
    expect(data['upcoming']['nodes']).to eq([{ 'id' => upcoming.id.to_s, 'startsAt' => upcoming.starts_at.iso8601,
                                               'previousBooking' => { 'id' => past.id.to_s } }])
    expect(data['all']['nodes'].pluck('id', 'status')).to eq([[upcoming.id.to_s, 'confirmed'],
                                                              [past.id.to_s, 'rescheduled']])
  end

  it 'lists system events, latest first, only to system admins' do
    failure = track_record(SystemEvent.error('google_contact_failed', user: participant, error: 'Server unavailable'))
    cleanup = track_record(SystemEvent.info('google_contact_cleanup_finished', program:))
    text = 'query($level: String) { events(level: $level) { nodes { id level kind description message user { name } ' \
           'program { name } } } }'
    expect(query(text)['events']['nodes']).to eq([])
    coordinator.update!(roles: ['system_admin'])
    nodes = query(text)['events']['nodes'].index_by { it['id'] }
    expect(nodes.keys.first(2)).to eq([cleanup.id.to_s, failure.id.to_s])
    expect(nodes[failure.id.to_s]).to include('level' => 'error', 'kind' => 'google_contact_failed',
                                              'message' => 'Server unavailable', 'program' => nil)
    expect(nodes[failure.id.to_s]['user']).to eq('name' => participant.name)
    expect(nodes[cleanup.id.to_s]).to include('level' => 'info', 'description' => cleanup.description,
                                              'program' => { 'name' => 'Alpha' }, 'user' => nil)
    errors = query(text, level: 'error')['events']['nodes'].pluck('id')
    expect(errors).to include(failure.id.to_s)
    expect(errors).not_to include(cleanup.id.to_s)
  end
end
