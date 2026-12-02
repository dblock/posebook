# frozen_string_literal: true

require 'rails_helper'
require 'hyperclient'
require 'faraday/rack'

RSpec.describe 'API', :aggregate_failures, :database, type: :request do
  include ActiveSupport::Testing::TimeHelpers

  let(:coordinator) { create_user(name: 'Api Coordinator', display_name: 'Coordinator') }
  let(:program) { create_program(name: 'Api Figure Drawing', pay: 25, instructions: 'Private instructions') }
  let(:token) { track_record(ApiToken.create!(user: coordinator, name: 'Laptop')) }
  let(:media_type) { 'application/vnd.posebook-v1+json' }

  before { grant_coordinator_access(program, coordinator) }

  def api_get(path, secret: token.secret, accept: media_type, **params)
    get "/api#{path}", params:, headers: { 'Authorization' => "Bearer #{secret}", 'Accept' => accept }.compact
    json
  end

  # parsed_body only decodes the media types Rails registers, not application/hal+json.
  def json
    JSON.parse(response.body) # rubocop:disable Rails/ResponseParsedBody -- HAL is not a registered Rails media type.
  end

  def client(secret = token.secret)
    Hyperclient.new('http://www.example.com/api') do |api|
      api.headers['Authorization'] = "Bearer #{secret}"
      api.headers['Accept'] = 'application/vnd.posebook-v1+hal+json'
      api.connection(default: false) do |conn|
        conn.request :hal_json
        conn.response :hal_json, content_type: /\bjson$/
        conn.response :follow_redirects
        conn.adapter :rack, Rails.application
      end
    end
  end

  it 'navigates from the root to the current user and managed programs through HAL links' do
    api = client
    expect(api._links.self._url).to eq('http://www.example.com/api')
    expect(api.current_user.name).to eq('Api Coordinator')
    programs = api.programs._embedded.programs
    expect(programs.map(&:name)).to eq(['Api Figure Drawing'])
    expect(programs.first.pay).to eq('25.0')
    expect(programs.first.instructions).to eq('Private instructions')
    expect(programs.first.venue_id).to eq(program.venue_id.to_s)
    expect(programs.first.available_weekdays).to eq(program.available_weekdays)
    expect(Time.iso8601(programs.first.created_at)).to be_within(1.second).of(program.created_at)
    expect(programs.first._links.alternate._url).to eq("http://www.example.com/programs/#{program.slug}")
    expect(api.program(id: program.slug).name).to eq('Api Figure Drawing')
    expect(api.program(id: program.id.to_s)._links.self._url).to eq("http://www.example.com/api/programs/#{program.id}")
  end

  it 'redirects the current user to their user resource' do
    get '/api/current_user', headers: { 'Authorization' => "Bearer #{token.secret}" }
    expect(response).to have_http_status(:found)
    expect(response.headers['Location']).to eq("http://www.example.com/api/users/#{coordinator.id}")
    expect(json).to eq('_links' => { 'user' => { 'href' => "http://www.example.com/api/users/#{coordinator.id}" } })
    api_get('/current_user', secret: nil)
    expect(response).to have_http_status(:unauthorized)
    api_get('/user')
    expect(response).to have_http_status(:not_found)
  end

  it 'serves your own user with account settings at its one URL' do
    api = client
    account = api.current_user._resource
    expect(account._links.self._url).to eq("http://www.example.com/api/users/#{coordinator.id}")
    expect(account._links.alternate._url).to eq('http://www.example.com/profile')
    expect(api.user(id: coordinator.id.to_s).email).to eq(coordinator.email)
    expect(account.to_h.slice('roles', 'booking_reminders_enabled'))
      .to eq('roles' => [], 'booking_reminders_enabled' => true)
    expect(account.to_h.keys).not_to include('password_digest', 'session_version')
  end

  it 'serves HAL for the v1 media type, defaults to v1, and rejects unknown versions' do
    [media_type, 'application/vnd.posebook-v1+hal+json', 'application/hal+json', nil].each do |accept|
      body = api_get("/users/#{coordinator.id}", accept:)
      expect(response).to have_http_status(:ok)
      expect(response.media_type).to eq('application/hal+json')
      expect(body['_links']['self']['href']).to eq("http://www.example.com/api/users/#{coordinator.id}")
    end
    body = api_get("/users/#{coordinator.id}", accept: 'application/vnd.posebook-v2+json')
    expect(response).to have_http_status(:not_acceptable)
    expect(body).to eq('error' => 'This API version is not supported. Request application/vnd.posebook-v1+json.')
  end

  it 'requires a valid token for an active account' do
    [nil, 'posebook_unknown', 'not-a-token'].each do |secret|
      body = api_get('/', secret:)
      expect(response).to have_http_status(:unauthorized)
      expect(response.headers['WWW-Authenticate']).to eq('Bearer realm="Posebook"')
      expect(body).to eq('error' => 'A valid API token is required.')
    end
    token
    coordinator.set(active: false)
    api_get('/')
    expect(response).to have_http_status(:unauthorized)
  end

  it 'stops accepting tokens when the account changes its password' do
    api_get('/')
    expect(response).to have_http_status(:ok)
    expect(coordinator.change_password(current_password: DatabaseHelpers::TEST_PASSWORD,
                                       password: 'another long test password',
                                       password_confirmation: 'another long test password')).to be_truthy
    api_get('/')
    expect(response).to have_http_status(:unauthorized)
  end

  it 'revalidates unchanged resources with ETags' do
    api_get("/users/#{coordinator.id}")
    etag = response.headers['ETag']
    expect(response.headers['Cache-Control']).to include('private', 'must-revalidate')
    get "/api/users/#{coordinator.id}", headers: { 'Authorization' => "Bearer #{token.secret}", 'Accept' => media_type,
                                                   'If-None-Match' => etag }
    expect(response).to have_http_status(:not_modified)
    coordinator.update!(display_name: 'Renamed')
    get "/api/users/#{coordinator.id}", headers: { 'Authorization' => "Bearer #{token.secret}", 'Accept' => media_type,
                                                   'If-None-Match' => etag }
    expect(response).to have_http_status(:ok)
  end

  it 'records token use at most once a minute' do
    api_get('/')
    used = token.reload.last_used_at
    expect(used).to be_within(5.seconds).of(Time.current)
    travel 30.seconds do
      api_get('/')
      expect(token.reload.last_used_at).to eq(used)
    end
    travel 2.minutes do
      api_get('/')
      expect(token.reload.last_used_at).to be > used
    end
  end

  it 'limits read tokens to reads' do
    post '/api/programs', headers: { 'Authorization' => "Bearer #{token.secret}" }
    expect(response).to have_http_status(:forbidden)
    expect(json).to eq('error' => 'This API token is read-only.')
    writer = track_record(ApiToken.create!(user: coordinator, name: 'Writer', access: 'read_write'))
    post '/api/programs', headers: { 'Authorization' => "Bearer #{writer.secret}" }
    expect(response).to have_http_status(:not_found)
  end

  it 'hides programs the user does not manage and pages with cursors' do
    other = create_program(name: 'Api Other Program')
    api_get("/programs/#{other.slug}")
    expect(response).to have_http_status(:not_found)
    expect(json).to eq('error' => 'Not found.')
    stub_const('CursorPage::PER_PAGE', 1)
    second = create_program(name: 'Api Second Program')
    grant_coordinator_access(second, coordinator)
    first_page = api_get('/programs')
    expect(first_page['_embedded']['programs'].pluck('name')).to eq(['Api Figure Drawing'])
    expect(first_page['_links']).not_to have_key('prev')
    next_url = first_page['_links']['next']['href']
    second_page = api_get(next_url.delete_prefix('http://www.example.com/api'))
    expect(second_page['_embedded']['programs'].pluck('name')).to eq(['Api Second Program'])
    expect(second_page['_links']).to have_key('prev')
    expect(second_page['_links']).not_to have_key('next')
  end

  it 'serves coordinated venues and venues of managed programs, linked from programs' do
    coordinated = create_venue(name: 'Api Coordinated Venue', instagram_handle: 'api_venue')
    grant_venue_access(coordinated, coordinator)
    unrelated = create_venue(name: 'Api Unrelated Venue')
    api = client
    venues = api.venues._embedded.venues
    expect(venues.map(&:name)).to eq(['Api Coordinated Venue', program.venue.name].sort)
    venue = api.programs._embedded.programs.first._links.venue._resource
    expect(venue.name).to eq(program.venue.name)
    expect(venue.address).to eq(program.venue.address)
    expect(venue._links.alternate._url).to eq("http://www.example.com/venues/#{program.venue.slug}")
    expect(venue._attributes.to_h).not_to include('booking_revision', 'notification_settings')
    expect(api.venue(id: coordinated.slug).instagram_handle).to eq('api_venue')
    api_get("/venues/#{unrelated.slug}")
    expect(response).to have_http_status(:not_found)
  end

  describe 'memberships' do
    let(:membership) do
      model = create_user(name: 'Api Model', display_name: 'Model', phone: '+12125550123', gender: 'female')
      grant_participant_access(program, model).tap { it.update!(notes: 'Prefers mornings') }
    end

    before { membership }

    it 'lists coordinators and participants of a managed program by joining date, filtered by role' do
      memberships = client.programs._embedded.programs.first._links.memberships._resource
      expect(memberships._links.self._url).to eq("http://www.example.com/api/programs/#{program.id}/memberships")
      coordinator_membership, participant = memberships._embedded.memberships
      expect(coordinator_membership.to_h.slice('user_id', 'roles'))
        .to eq('user_id' => coordinator.id.to_s, 'roles' => ['program_coordinator'])
      expect(coordinator_membership._links.alternate._url)
        .to eq("http://www.example.com/programs/#{program.id}/coordinators")
      expect(participant._links.alternate._url)
        .to eq("http://www.example.com/programs/#{program.id}/participants/#{membership.id}/edit")
      page = api_get("/programs/#{program.id}/memberships", role: 'participant')
      expect(page['_embedded']['memberships'].pluck('id')).to eq([membership.id.to_s])
      expect(page['_links']['self']['href']).to include('role=participant')
      api_get("/programs/#{program.id}/memberships", role: 'admin')
      expect(response).to have_http_status(:bad_request)
    end

    it 'links each membership to its program and its user' do
      participant = api_get("/programs/#{program.id}/memberships",
                            role: 'participant')['_embedded']['memberships'].first
      expect(participant.slice('notes', 'user_id', 'roles'))
        .to eq('notes' => 'Prefers mornings', 'user_id' => membership.user_id.to_s, 'roles' => ['participant'])
      participant = client.programs._embedded.programs.first._links.memberships._resource._embedded.memberships.last
      expect(participant._links.program._url).to eq("http://www.example.com/api/programs/#{program.id}")
      user = participant._links.user._resource
      expect(user.to_h.slice('name', 'email', 'phone', 'gender', 'active'))
        .to eq('name' => 'Api Model', 'email' => membership.user.email, 'phone' => '+12125550123', 'gender' => 'female',
               'active' => true)
      expect(user.to_h.keys).not_to include('roles', 'pending_email', 'email_verified_at', 'password_digest',
                                            'booking_reminders_enabled', 'application_reminders_enabled',
                                            'coordinator_notifications_enabled')
      expect(user._links.alternate._url).to eq("http://www.example.com/participants/#{membership.user_id}")
    end

    it 'finds memberships by program slug and hides users and programs outside the managed scope' do
      expect(api_get("/programs/#{program.slug}/memberships/#{membership.id}")['notes']).to eq('Prefers mornings')
      other = create_user(name: 'Api Co-Coordinator')
      grant_coordinator_access(program, other)
      expect(api_get("/users/#{other.id}")['name']).to eq('Api Co-Coordinator')
      api_get("/users/#{create_user(name: 'Api Stranger').id}")
      expect(response).to have_http_status(:not_found)
      api_get("/programs/#{create_program.id}/memberships")
      expect(response).to have_http_status(:not_found)
    end

    it "shows another user's Instagram handle only when they allow tagging, and always your own" do
      membership.user.update!(instagram_handle: 'api_model', instagram_tagging_allowed: true)
      expect(api_get("/users/#{membership.user_id}")['instagram_handle']).to eq('api_model')
      membership.user.update!(instagram_tagging_allowed: false)
      expect(api_get("/users/#{membership.user_id}")).not_to have_key('instagram_handle')
      coordinator.update!(instagram_handle: 'api_coordinator', instagram_tagging_allowed: false)
      expect(api_get("/users/#{coordinator.id}")['instagram_handle']).to eq('api_coordinator')
    end
  end

  describe 'bookings' do
    let(:bookings) do
      model = create_user(name: 'Booked Model')
      [-2, 1, 3].map do |days|
        ends_at = days.days.from_now.utc.change(hour: 21)
        track_booking(Booking.create!(program:, user: model, date: ends_at.to_date, time_zone: 'UTC',
                                      starts_at: ends_at - 3.hours, ends_at:))
      end
    end

    def ids(page) = page['_embedded']['bookings'].pluck('id')

    it 'pages upcoming bookings soonest first with the same as_of after time passes' do
      stub_const('CursorPage::PER_PAGE', 1)
      past, soon, later = bookings
      first = api_get("/programs/#{program.id}/bookings")
      expect(ids(first)).to eq([soon.id.to_s])
      expect(first['_links']['next']['href']).to include('when=upcoming', 'as_of=')
      travel_to(soon.ends_at + 1.hour) do
        get first['_links']['next']['href'], headers: { 'Authorization' => "Bearer #{token.secret}" }
        expect(ids(json)).to eq([later.id.to_s])
        expect(json['_links']).to include('prev')
        expect(ids(api_get("/programs/#{program.id}/bookings"))).to eq([later.id.to_s])
      end
      expect(ids(api_get("/programs/#{program.id}/bookings", when: 'past'))).to eq([past.id.to_s])
      soon.set(status: 'canceled', reason: 'Unwell')
      expect(ids(api_get("/programs/#{program.id}/bookings"))).to eq([later.id.to_s])
    end

    it 'lists all bookings newest first and links each to its booked user and program' do
      past, soon, later = bookings
      all = api_get("/programs/#{program.slug}/bookings", when: 'all')
      expect(ids(all)).to eq([later, soon, past].map { it.id.to_s })
      booking = all['_embedded']['bookings'].last
      expect(booking.slice('status', 'display_status', 'starts_at'))
        .to eq('status' => 'confirmed', 'display_status' => 'Completed', 'starts_at' => past.starts_at.as_json)
      expect(booking.keys).not_to include('time_changes', 'attendance_changes', 'lock_version', 'program_id')
      get booking['_links']['user']['href'], headers: { 'Authorization' => "Bearer #{token.secret}" }
      expect(json['name']).to eq('Booked Model')
      expect(api_get("/programs/#{program.id}/bookings/#{soon.id}")['_links']['program']['href'])
        .to eq("http://www.example.com/api/programs/#{program.id}")
      api_get("/programs/#{program.id}/bookings", when: 'soon')
      expect(response).to have_http_status(:bad_request)
      api_get("/programs/#{create_program.id}/bookings/#{soon.id}")
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'photos' do
    let(:photos) { [true, false].map { |shown| track_record(program.photos.create!(public: shown)) } }

    def photo_ids(page) = page['_embedded']['photos'].pluck('id')

    it 'lists program photos with image and thumbnail links' do
      shown, hidden = photos
      page = api_get(URI(api_get("/programs/#{program.id}")['_links']['photos']['href']).path.delete_prefix('/api'))
      expect(photo_ids(page)).to eq([shown, hidden].map { it.id.to_s })
      photo = page['_embedded']['photos'].last
      expect(photo.slice('public')).to eq('public' => false)
      expect(photo.keys).not_to include('image_id', 'thumbnail_id')
      expect(photo['_links'].transform_values { it['href'] }).to include(
        'program' => "http://www.example.com/api/programs/#{program.id}",
        'image' => "http://www.example.com/programs/#{program.id}/photos/#{hidden.id}",
        'thumbnail' => "http://www.example.com/programs/#{program.id}/photos/#{hidden.id}?thumbnail=1"
      )
      expect(photo['_links']['image']['type']).to eq('image/webp')
    end

    it 'shows public venue photos to program managers and every profile photo of their participants' do
      venue = program.venue
      shown, hidden = [true, false].map { |value| track_record(venue.photos.create!(public: value)) }
      expect(photo_ids(api_get("/venues/#{venue.id}/photos"))).to eq([shown.id.to_s])
      api_get("/venues/#{venue.id}/photos/#{hidden.id}")
      expect(response).to have_http_status(:not_found)
      model = create_user(name: 'Photo Model')
      grant_participant_access(program, model)
      profile = [true, false].map { model.profile_photos.create!(public: it) }
      page = api_get("/users/#{model.id}/photos")
      expect(photo_ids(page)).to eq(profile.map { it.id.to_s })
      expect(page['_links'].keys).to contain_exactly('self', 'first')
      expect(api_get("/users/#{model.id}/photos/#{profile.last.id}")['_links']['image']['href'])
        .to eq("http://www.example.com/participants/#{model.id}/photos/#{profile.last.id}")
      api_get("/users/#{model.id}/photos/#{BSON::ObjectId.new}")
      expect(response).to have_http_status(:not_found)
    end
  end

  it 'publishes OpenAPI documentation without a token' do
    get '/api/docs'
    expect(response).to have_http_status(:ok)
    expect(json['basePath']).to eq('/api')
    expect(json['paths'].keys).to contain_exactly('/', '/current_user', '/programs', '/programs/{id}', '/venues',
                                                  '/venues/{id}', '/programs/{program_id}/memberships',
                                                  '/programs/{program_id}/memberships/{id}', '/users/{id}',
                                                  '/programs/{program_id}/bookings',
                                                  '/programs/{program_id}/bookings/{id}',
                                                  '/programs/{program_id}/photos', '/programs/{program_id}/photos/{id}',
                                                  '/venues/{venue_id}/photos', '/venues/{venue_id}/photos/{id}',
                                                  '/users/{user_id}/photos', '/users/{user_id}/photos/{id}')
    expect(json['definitions'].keys).to include('Api_Presenters_ProgramsPresenter', 'Api_Presenters_ProgramPresenter')
    pay = json.dig('definitions', 'Api_Presenters_ProgramPresenter', 'properties', 'pay')
    expect(pay['description']).to eq('Pay, as a decimal string.')
  end

  it 'returns not found for unknown paths' do
    api_get('/unknown')
    expect(response).to have_http_status(:not_found)
    expect(json).to eq('error' => 'Not found.')
  end
end
