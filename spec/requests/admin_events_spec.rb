# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Administrator system events', :aggregate_failures, :database, type: :request do
  let(:admin) { create_user(name: 'Events Administrator', roles: ['system_admin']) }
  let(:program) { create_program }
  let(:participant) { create_user(name: 'Failing Model') }
  let!(:failure) do
    SystemEvent.error('google_contact_failed', user: participant, message: 'Server unavailable')
  end
  let!(:cleanup) { SystemEvent.info('google_contact_cleanup_finished', program: program) }

  after { SystemEvent.in(id: [failure.id, cleanup.id]).delete_all }

  def event_row(event) = response.parsed_body.at_css("tr[data-event='#{event.id}']")

  it 'requires an active system administrator' do
    get admin_events_path
    expect(response).to redirect_to(new_session_path)
    sign_in(create_user)
    get admin_events_path
    expect(response).to have_http_status(:forbidden)
  end

  it 'lists events with their subjects and filters errors' do
    sign_in(admin)
    get admin_events_path
    expect(event_row(failure).text).to include('Error', 'failed to sync', 'Failing Model', 'Server unavailable')
    expect(event_row(failure).at_css("a[href='#{admin_user_path(participant)}']")).to be_present
    expect(event_row(cleanup).text).to include('Info', 'Removed a program')
    expect(event_row(cleanup).at_css("a[href='#{program_path(program)}']")).to be_present
    expect(response.parsed_body.at_css("nav a[href='#{admin_events_path}']")).to be_present
    get admin_events_path(level: 'error')
    expect(event_row(failure)).to be_present
    expect(event_row(cleanup)).to be_nil
    get admin_events_path(level: 'bogus')
    expect(response).to have_http_status(:bad_request)
  end
end
