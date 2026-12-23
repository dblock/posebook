# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Schedule exceptions', :aggregate_failures, :database, type: :system do
  let(:program) { create_program }
  let(:admin) { create_user(roles: ['system_admin']) }

  before do
    track_record(ProgramScheduleMutation.new(program: program, user: admin)
      .call(date: (Date.current + 10).iso8601, mode: 'closed', reason: 'Holiday closure.'))
    sign_in_through_browser(admin)
  end

  it 'fits every width and deletes an exception' do
    visit exceptions_program_schedule_path(program)
    each_viewport do |viewport|
      expect(page).to have_button('Delete')
      expect_no_horizontal_overflow
      capture_screenshot("schedule-exceptions-#{viewport}")
    end
    click_on 'Delete'
    expect(page).to have_text('No schedule exceptions.')
  end
end
