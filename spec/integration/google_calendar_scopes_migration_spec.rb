# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleCalendarScopesMigration, :aggregate_failures, :database do
  let(:organizer) { create_user }

  def connect(scopes)
    record = GoogleCalendarConnection.new(program: create_program, connected_by: organizer,
                                          calendar_id: 'scopes-calendar@example.test', granted_scopes: scopes)
    record.refresh_token = 'synthetic-refresh-token'
    track_record(record.tap(&:save!))
  end

  it 'records calendar permissions only for connections saved without granted scopes and is safe to repeat' do
    missing = connect([])
    missing.unset(:granted_scopes)
    empty = connect([])
    granted = connect(GoogleCalendarConnection::SCOPES)
    connections = GoogleCalendarConnection.where(:id.in => [missing.id, empty.id, granted.id])
    expect(connections.with_calendar_access.pluck(:id)).to eq([granted.id])

    2.times { described_class.call(connections) }
    expect(missing.reload).to have_attributes(granted_scopes: GoogleCalendarConnection::CALENDAR_SCOPES,
                                              calendar_access?: true, contacts_access?: false)
    expect(empty.reload.granted_scopes).to eq(GoogleCalendarConnection::CALENDAR_SCOPES)
    expect(granted.reload.granted_scopes).to eq(GoogleCalendarConnection::SCOPES)
    expect(connections.with_calendar_access.count).to eq(3)
  end
end
