# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleContactCleanup, :aggregate_failures, :database do
  include ActiveSupport::Testing::TimeHelpers

  include_context 'with Google Contacts'

  let!(:connection) { connect }

  before do
    GoogleContact.enqueue_program(program)
    drain
  end

  after do
    described_class.where(google_account_id: account).delete_all
    SystemEvent.where(program_id: program.id).delete_all
  end

  def cleanup = described_class.where(google_account_id: account).first

  def finish
    drain
    described_class.process_all
  end

  def disconnect
    described_class.retire(connection) { connection.update!(enabled: false, encrypted_refresh_token: nil) }
  end

  it 'deletes contacts and labels after the calendar is disconnected, then forgets the token' do
    expect(google.contacts).not_to be_empty
    disconnect
    expect(cleanup.encrypted_refresh_token).to be_present
    finish
    expect(google.contacts).to be_empty
    expect(google.groups).to be_empty
    expect(GoogleContactLabel.where(google_account_id: account)).to be_empty
    expect(cleanup).to be_nil
    expect(SystemEvent.where(program_id: program.id).pluck(:kind)).to eq(['google_contact_cleanup_finished'])
  end

  it 'deletes contacts and labels when contacts sync is turned off' do
    GoogleSyncOptionsUpdate.new(connection, sync_calendar: true, sync_contacts: false).apply
    finish
    expect(google.contacts).to be_empty
    expect(google.groups).to be_empty
    expect(cleanup).to be_nil
  end

  it 'deletes contacts from the previous account when a different account connects' do
    described_class.retire(connection) { connection.update!(google_account_id: "other-#{account}") }
    finish
    expect(google.contacts).to be_empty
    expect(GoogleContactLabel.where(google_account_id: account)).to be_empty
  end

  it 'keeps contacts when the same account keeps syncing them' do
    described_class.retire(connection) { connection.update!(sync_calendar: false) }
    expect(cleanup).to be_nil
    described_class.retire(connection) { connection.update!(sync_contacts: false) }
    connection.update!(sync_contacts: true)
    finish
    expect(cleanup).to be_nil
    expect(google.contact_named('Avery Model')).to be_present
    expect(google.groups).not_to be_empty
  end

  it 'gives up after a week and leaves the remaining contacts in Google' do
    google.fail_next(:delete_person_contact, 401)
    disconnect
    drain
    travel(described_class::LIFETIME + 1.minute) { described_class.process_all }
    expect(cleanup).to be_nil
    expect(contact(participant).due_at).to be_nil
    expect(google.contact_named('Avery Model')).to be_present
    expect(SystemEvent.errors.where(program_id: program.id).pluck(:kind)).to eq(['google_contact_cleanup_expired'])
  end
end
