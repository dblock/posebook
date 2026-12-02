# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API tokens', :aggregate_failures, :database, type: :system do
  let(:user) { create_user }

  before { sign_in_through_browser(user) }

  it 'creates, copies, and revokes a token at every width' do
    visit api_profile_path
    expect(page).to have_text('No API tokens.')
    fill_in 'Token Name', with: 'Texting Assistant'
    click_on 'Create API Token'
    expect(page).to have_field('New API Token', readonly: true, with: /\Aposebook_/)
    expect(page).to have_css('table.api-tokens td', text: 'Texting Assistant')
    expect(page).to have_field('api_example', readonly: true, with: /Bearer posebook_/)
    each_viewport do |viewport|
      expect_no_horizontal_overflow
      capture_screenshot("api-tokens-#{viewport}")
    end
    token = track_record(ApiToken.for_user(user).first)
    expect(page).to have_css('button[aria-label="Revoke API token Texting Assistant"]')
    within("tr[data-api-token='#{token.id}']") { click_on 'Revoke' }
    expect(page).to have_css('[role="status"]', text: 'API token revoked.')
    expect(page).to have_text('No API tokens.')
    expect(page).to have_no_field('New API Token')
  end
end
