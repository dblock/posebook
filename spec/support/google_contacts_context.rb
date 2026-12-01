# frozen_string_literal: true

require 'vips'

RSpec.shared_context 'with Google Contacts' do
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
    GoogleContact.where(google_account_id: account).delete_all
    GoogleContactLabel.where(google_account_id: account).delete_all
  end

  def connect(target = program, by: organizer, contacts: true)
    record = GoogleCalendarConnection.new(program: target, connected_by: by, calendar_id: 'c@example.test',
                                          google_account_id: account, sync_contacts: contacts,
                                          granted_scopes: GoogleCalendarConnection::SCOPES)
    record.refresh_token = 'synthetic-refresh-token'
    track_record(record.tap(&:save!))
  end

  def sync_program(target = program, **)
    connect(target, **).tap do
      GoogleContact.enqueue_program(target)
      drain
    end
  end

  def drain
    nil while GoogleContact.process_next
  end

  def contact(user)
    GoogleContact.find_by(google_account_id: account, user_id: user.id)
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
end
