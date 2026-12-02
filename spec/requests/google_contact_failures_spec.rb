# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Google Contacts sync failures', :aggregate_failures, :database, type: :request do
  include_context 'with Google Contacts'

  let(:coordinator) { create_user(name: 'Second Coordinator') }

  before do
    grant_coordinator_access(program, coordinator)
    connect
    [participant, coordinator].each do |user|
      google.fail_next(:create_person_contact, 500)
      GoogleContact.enqueue(account, user.id)
      GoogleContact.process_next
    end
    sign_in(organizer)
  end

  def badge(user) = response.parsed_body.at_css("[data-contact-sync-failure='#{user.id}']")

  it 'records one error event per failing contact and shows the failures to coordinators' do
    GoogleContact.where(google_account_id: account).set(due_at: Time.current)
    google.fail_next(:create_person_contact, 500)
    GoogleContact.process_next
    expect(SystemEvent.errors.where(kind: 'google_contact_failed', :user_id.in => [participant.id, coordinator.id])
                      .pluck(:user_id))
      .to contain_exactly(participant.id, coordinator.id)
    get program_google_sync_path(program)
    expect(response.parsed_body.css('.google-sync-status .status-label').map(&:text)).to eq(['2 Contacts Failed'])
    expect(badge(participant).text).to include('Avery Model', "#{Google::Apis::ServerError}: ")
    expect(response.parsed_body.at_css('#contact-sync-failures')).to be_present
    get program_participants_path(program)
    expect(badge(participant).text).to include('Contact Sync Failed')
    expect(badge(participant)['title']).to start_with("#{Google::Apis::ServerError}: ")
    expect(badge(participant).parent['href']).to eq(program_google_sync_path(program, anchor: 'contact-sync-failures'))
    grant_venue_access(program.venue, organizer)
    get program_coordinators_path(program)
    expect(badge(coordinator).text).to include('Contact Sync Failed')
  end

  it 'records recovery and clears the failure once the contact syncs' do
    GoogleContact.where(google_account_id: account).set(due_at: Time.current)
    drain
    expect(SystemEvent.where(kind: 'google_contact_recovered', user_id: participant.id)).to exist
    get program_participants_path(program)
    expect(badge(participant)).to be_nil
    get program_google_sync_path(program)
    expect(response.parsed_body.at_css('.contact-sync-failures')).to be_nil
    expect(response.parsed_body.at_css('[data-sync-status="in-sync"]').text).to eq('✓ In Sync')
  end
end
