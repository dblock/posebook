# frozen_string_literal: true

# Records the calendar permissions of connections saved before granted scopes were stored. Those connections could
# only be saved after Google granted calendar access, so they hold the calendar scopes but not contacts.
class GoogleCalendarScopesMigration
  def self.call(connections = GoogleCalendarConnection.all)
    missing = connections.any_of({ granted_scopes: { '$exists' => false } }, { granted_scopes: nil },
                                 { granted_scopes: [] })
    GoogleCalendarConnection.collection.update_many(
      missing.selector, '$set' => { granted_scopes: GoogleCalendarConnection::CALENDAR_SCOPES }
    )
  end
end
