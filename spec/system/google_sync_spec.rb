# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Google Sync settings', :aggregate_failures, :database, type: :system do
  include_context 'with Google Contacts'

  before do
    allow(GoogleCalendarConnection).to receive(:configured?).and_return(true)
    sign_in_through_browser(organizer)
  end

  it 'offers one connect form before a program is connected' do
    each_viewport do |viewport|
      visit program_google_sync_path(program)
      expect(page).to have_css('h1', text: 'Google Sync')
      expect(page).to have_field('Sync Contacts', count: 1)
      expect(page).to have_button('Connect')
      expect(page).to have_no_button('Disconnect')
      expect_no_horizontal_overflow
      capture_screenshot("google-sync-connect-#{viewport}")
    end
  end

  it 'shows a connected program one set of options with Save, Reconnect, and Disconnect on one line' do
    connect
    each_viewport do |viewport|
      visit program_google_sync_path(program)
      expect(page).to have_field('Sync Contacts', count: 1, checked: true)
      expect(page).to have_no_field('Google Calendar ID')
      expect(page).to have_css('.google-sync-status .status-label-success', exact_text: '✓ In Sync')
      # The row wraps rather than overflowing on smaller screens, where font metrics decide the break.
      labels = viewport == :desktop ? %w[Save Reconnect Disconnect] : %w[Save Reconnect]
      tops = labels.map { |label| top_of(find_button(label)) }
      expect(tops.uniq.size).to eq(1), "#{viewport} buttons are at #{tops}"
      expect_no_horizontal_overflow
      capture_screenshot("google-sync-connected-#{viewport}")
    end
  end

  it 'shows pending changes as badges instead of In Sync' do
    connect
    GoogleContact.enqueue(account, participant.id)
    each_viewport do |viewport|
      visit program_google_sync_path(program)
      expect(page).to have_css('.google-sync-status .status-label-warning', exact_text: '1 Contact Syncing')
      expect(page).to have_no_text('In Sync')
      expect_no_horizontal_overflow
      capture_screenshot("google-sync-pending-#{viewport}")
    end
  end

  it 'saves sync options from the button outside the options form' do
    record = connect
    visit program_google_sync_path(program)
    uncheck 'Sync Calendar'
    click_on 'Save'
    expect(page).to have_text('Calendar sync turned off')
    expect(record.reload.sync_calendar).to be(false)
  end
end
