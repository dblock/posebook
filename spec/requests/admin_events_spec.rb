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

  it 'expands the stack of an error with application frames marked' do
    error = RuntimeError.new('Quota exceeded for key=secret-value')
    gem_frame = 'google-apis-core-1.0/lib/google/apis/core/http_command.rb:10'
    error.set_backtrace(["#{Rails.root.join('app/models/google_contact.rb')}:85",
                         "#{Gem.path.first}/gems/#{gem_frame}"])
    event = SystemEvent.error('google_contact_failed', user: participant, error:)
    sign_in(admin)
    get admin_events_path
    expect(event_row(event).at_css('.event-details').text)
      .to include("#{RuntimeError}: Quota exceeded for key=[FILTERED]")
    expect(event_row(event).at_css('summary')['aria-controls']).to eq("event-stack-#{event.id}")
    stack = response.parsed_body.at_css("#event-stack-#{event.id} .event-stack pre")
    expect(stack.css('mark.app-frame').map(&:text)).to eq(['app/models/google_contact.rb:85'])
    expect(stack.text).to include(gem_frame)
    expect(response.body).not_to include('secret-value', Gem.path.first)
    expect(event_row(failure).at_css('summary')).to be_nil
    expect(response.parsed_body.at_css("#event-stack-#{failure.id}")).to be_nil
  end
end
