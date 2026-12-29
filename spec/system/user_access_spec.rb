# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'User access', :aggregate_failures, :database, type: :system do
  let(:admin) { create_user(name: 'Avery Admin', roles: ['system_admin']) }
  let!(:member) { create_user(name: 'Morgan Member') }
  let(:row) { find_by_id("user_#{member.id}") }

  before { sign_in_through_browser(admin) }

  it 'fits desktop account tables and keeps narrow pages contained' do
    member.update!(name: 'Morgan Member With A Longer Account Name')
    each_viewport do |viewport|
      visit admin_users_path
      expect(width_of(find('.user-accounts'))).to be <= width_of(find('.table-scroll')) if viewport == :desktop
      expect_no_horizontal_overflow
      capture_screenshot("compact-user-accounts-#{viewport}")
    end
  end

  def expect_user_rows(count, text: nil)
    expect(page).to have_css('.user-accounts tbody tr', count: count, text: text)
    expect_no_horizontal_overflow
  end

  context 'with more users than fit on one page' do
    before do
      stub_const('CursorPage::PER_PAGE', 2)
      create_user(name: 'Zed Last Participant')
    end

    it 'pages through the users table at every viewport' do
      each_viewport do |viewport|
        visit admin_users_path
        expect_user_rows(2)
        capture_screenshot("admin-users-first-page-#{viewport}")
        within('.participant-pagination') { click_on 'Next' }
        expect_user_rows(1, text: 'Zed Last Participant')
        expect(page).to have_link('First', href: admin_users_path)
        capture_screenshot("admin-users-last-page-#{viewport}")
      end
    end

    it 'pages through the users table without JavaScript' do
      without_javascript do
        resize_to(:narrow)
        visit admin_users_path
        within('.participant-pagination') { click_on 'Next' }
        within('.participant-pagination') { click_on 'Previous' }
        expect_user_rows(2)
      end
    end
  end

  it 'deactivates and reactivates a user without reloading the page' do
    visit admin_users_path
    mark_page

    row.click_on('Deactivate')
    expect(row).to have_text('Inactive')
    expect(row).to have_button('Reactivate')
    expect(page).to have_css('.flash', text: 'Account access updated.', count: 1)
    capture_screenshot('user-access-flash')
    expect(member.reload).not_to be_active

    row.click_on('Reactivate')
    expect(row).to have_button('Deactivate')
    expect(page).to have_css('.flash', count: 1)
    expect(member.reload).to be_active
    expect_unchanged_page

    dismiss = find('button[aria-label="Dismiss"]')
    expect(width_of(dismiss)).to be >= 44
    dismiss.click
    expect(page).to have_no_css('.flash')
  end

  it 'reloads the page without JavaScript' do
    without_javascript do
      visit admin_users_path
      row.click_on('Deactivate')
      expect(row).to have_button('Reactivate')
      expect(member.reload).not_to be_active
    end
  end
end
