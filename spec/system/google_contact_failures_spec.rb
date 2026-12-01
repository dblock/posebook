# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Google Contacts sync failures', :aggregate_failures, :database, type: :system do
  include_context 'with Google Contacts'

  let(:organizer) { create_user(name: 'Connecting Organizer', roles: ['system_admin']) }

  before do
    connect
    google.fail_next(:create_person_contact, 500)
    GoogleContact.enqueue(account, participant.id)
    GoogleContact.process_next
    sign_in_through_browser(organizer)
  end

  after { SystemEvent.where(user_id: participant.id).delete_all }

  it 'shows failing contacts to coordinators and failure events to system admins at every viewport' do
    each_viewport do |viewport|
      visit program_participants_path(program)
      badge = find("[data-contact-sync-failure='#{participant.id}']", text: 'Contact Sync Failed')
      expect(badge[:title]).to include('Server')
      expect_no_horizontal_overflow
      capture_screenshot("contact-sync-failed-badge-#{viewport}")
      visit program_google_calendar_path(program)
      expect(page).to have_text('1 contact failed to sync')
      expect(page).to have_css(".contact-sync-failures [data-contact-sync-failure='#{participant.id}']",
                               text: 'Avery Model')
      expect_no_horizontal_overflow
      capture_screenshot("contact-sync-failures-#{viewport}")
      visit admin_events_path(level: 'error')
      expect(page).to have_css('.system-events tbody tr', text: 'Avery Model')
      expect_no_horizontal_overflow
      capture_screenshot("admin-events-errors-#{viewport}")
    end
  end
end
