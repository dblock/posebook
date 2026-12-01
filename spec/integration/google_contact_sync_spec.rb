# frozen_string_literal: true

require 'rails_helper'
require 'vips'

RSpec.describe GoogleContact, :aggregate_failures, :database do
  let(:account) { "account-#{SecureRandom.hex(4)}" }
  let(:google) { FakePeopleService.new }
  let(:organizer) { create_user(name: 'Connecting Organizer') }
  let(:program) { create_program(name: "Life Drawing #{SecureRandom.hex(3)}") }
  let(:participant) do
    create_user(name: 'Avery Model', display_name: 'Avery', phone: '+12025550123', gender: 'female',
                instagram_handle: 'avery_model')
  end

  before do
    grant_coordinator_access(program, organizer)
    grant_participant_access(program, participant)
    auth = instance_double(Google::Auth::UserRefreshCredentials, :refresh_token= => nil)
    allow(GoogleCalendarConnection).to receive_messages(credentials: auth, people_service: google)
  end

  after do
    described_class.where(google_account_id: account).delete_all
    GoogleContactLabel.where(google_account_id: account).delete_all
  end

  def connect(target = program, by: organizer, contacts: true)
    record = GoogleCalendarConnection.new(program: target, connected_by: by, calendar_id: 'c@example.test',
                                          google_account_id: account, sync_contacts: contacts,
                                          granted_scopes: GoogleCalendarConnection::SCOPES)
    record.refresh_token = 'synthetic-refresh-token'
    track_record(record.tap(&:save!))
  end

  def drain
    nil while described_class.process_next
  end

  def contact(user)
    described_class.find_by(google_account_id: account, user_id: user.id)
  end

  def person(user)
    google.contacts.fetch(contact(user).resource_name).person
  end

  def add_photo(user)
    Tempfile.create(['contact', '.png']) do |file|
      file.binmode.write(Vips::Image.black(30, 40).new_from_image([160, 80, 60]).write_to_buffer('.png'))
      file.flush
      ProfilePhoto.add(user, ActionDispatch::Http::UploadedFile.new(tempfile: file, filename: 'photo.png',
                                                                    type: 'image/png'))
    end
  end

  it 'adds program and venue coordinators and models with labels, but not the connecting coordinator' do
    coordinator = create_user(name: 'Program Coordinator')
    venue_coordinator = create_user(name: 'Venue Coordinator')
    grant_coordinator_access(program, coordinator)
    grant_venue_access(program.venue, venue_coordinator)
    connect
    described_class.enqueue_program(program)
    drain
    expect(google.contacts.size).to eq(3)
    expect(google.contact_named('Connecting Organizer')).to be_nil
    expect(google.members("Posebook: #{program.name}").size).to eq(3)
    expect(google.members("Posebook: #{program.name} Coordinators"))
      .to contain_exactly(contact(coordinator).resource_name, contact(venue_coordinator).resource_name)
  end

  it 'copies profile details but never private notes or program display name overrides' do
    program.memberships.find_by(user_id: participant.id).update!(notes: 'Private note', display_name_override: 'Ave')
    connect
    described_class.enqueue_program(program)
    drain
    expect(person(participant).to_json).not_to include('Private note', 'Ave"')
    expect(person(participant)).to have_attributes(
      nicknames: [have_attributes(value: 'Avery')], phone_numbers: [have_attributes(value: '+12025550123')],
      email_addresses: [have_attributes(value: participant.email)], genders: [have_attributes(value: 'female')],
      urls: [have_attributes(value: 'https://www.instagram.com/avery_model/', type: 'Instagram')],
      client_data: [have_attributes(key: 'posebook', value: participant.id.to_s)]
    )
  end

  it 'updates owned fields with a fresh etag and skips unchanged profiles' do
    connect
    described_class.enqueue_program(program)
    drain
    participant.update!(phone: '+12025550199')
    described_class.enqueue(account, participant.id)
    drain
    expect(person(participant).phone_numbers.map(&:value)).to eq(['+12025550199'])
    expect(google.calls.count(:update_person_contact)).to eq(1)
    described_class.enqueue(account, participant.id)
    drain
    expect(google.calls.count(:update_person_contact)).to eq(1)
    expect(google.calls.count(:create_person_contact)).to eq(1)
  end

  it 'uploads the first default photo as JPEG and removes it when the photo goes away' do
    connect
    photo = add_photo(participant)
    described_class.enqueue_program(program)
    drain
    bytes = google.contacts.fetch(contact(participant).resource_name).photo
    expect(bytes.b).to start_with("\xFF\xD8".b)
    expect(contact(participant).photo_id).to eq(photo.id)
    photo.remove(participant.reload)
    described_class.enqueue(account, participant.id)
    drain
    expect(google.contacts.fetch(contact(participant).resource_name).photo).to be_nil
  end

  it 'removes a label when someone leaves a program and deletes the contact once no labels remain' do
    other = create_program(name: "Portraits #{SecureRandom.hex(3)}")
    grant_coordinator_access(other, organizer)
    grant_participant_access(other, participant)
    [program, other].each { |target| described_class.enqueue_program(connect(target).program) }
    drain
    resource = contact(participant).resource_name
    program.memberships.find_by(user_id: participant.id).pull(roles: 'participant')
    described_class.enqueue(account, participant.id)
    drain
    expect(google.members("Posebook: #{program.name}")).to be_empty
    expect(google.members("Posebook: #{other.name}")).to eq([resource])
    other.memberships.find_by(user_id: participant.id).pull(roles: 'participant')
    described_class.enqueue(account, participant.id)
    drain
    expect(google.contacts).not_to have_key(resource)
    expect(contact(participant)).to have_attributes(resource_name: nil, label_ids: [])
  end

  it 'deletes contacts of deactivated people and when contacts sync turns off' do
    second = create_user(name: 'Second Model')
    grant_participant_access(program, second)
    connection = connect
    described_class.enqueue_program(program)
    drain
    participant.deactivate
    described_class.enqueue(account, participant.id)
    drain
    expect(google.contact_named('Avery Model')).to be_nil
    connection.update!(sync_contacts: false)
    described_class.enqueue_program(program)
    drain
    expect(google.contacts).to be_empty
  end

  it 'recreates contacts and labels deleted in Google and follows program renames' do
    connect
    described_class.enqueue_program(program)
    drain
    google.contacts.clear
    google.groups.clear
    participant.update!(display_name: 'Ave')
    program.update!(name: "#{program.name} Renamed")
    described_class.enqueue(account, participant.id)
    drain
    expect(person(participant).nicknames.map(&:value)).to eq(['Ave'])
    expect(google.members("Posebook: #{program.name}")).to eq([contact(participant).resource_name])
    program.update!(name: "#{program.name} Again")
    described_class.enqueue(account, participant.id)
    drain
    expect(google.groups.values.pluck(:name)).to include("Posebook: #{program.name}")
    expect(google.calls.count(:update_contact_group)).to eq(1)
  end

  it 'holds contacts without writing while the connecting coordinator lacks access' do
    connect
    described_class.enqueue_program(program)
    drain
    calls = google.calls.size
    program.memberships.find_by(user_id: organizer.id).pull(roles: 'program_coordinator')
    described_class.enqueue(account, participant.id)
    drain
    expect(contact(participant)).to have_attributes(last_error: 'organizer access required', attempts: 1)
    expect(google.calls.size).to eq(calls)
  end

  it 'records only error classes and retries with backoff' do
    connect
    google.fail_next(:create_person_contact, 503)
    described_class.enqueue(account, participant.id)
    drain
    record = contact(participant)
    expect(record).to have_attributes(last_error: Google::Apis::ServerError.name, attempts: 1, resource_name: nil)
    expect(record.due_at).to be > Time.current
    record.set(due_at: Time.current)
    drain
    expect(contact(participant)).to have_attributes(last_error: nil, attempts: 0)
    expect(google.contacts.size).to eq(1)
  end

  it 'drains due contacts from the recurring job' do
    connect
    described_class.enqueue(account, participant.id)
    GoogleContactSyncJob.perform_now
    expect(contact(participant).resource_name).to be_present
  end
end
