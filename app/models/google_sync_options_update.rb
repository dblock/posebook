# frozen_string_literal: true

# Applies a connection's Sync Calendar and Sync Contacts options and queues the Google changes they imply.
class GoogleSyncOptionsUpdate
  def initialize(connection, sync_calendar:, sync_contacts:)
    @connection = connection
    @sync_calendar = sync_calendar
    @sync_contacts = sync_contacts
  end

  # Turning contacts on needs Google's contacts permission first; the caller asks Google when this is true.
  def authorization_required?
    @sync_contacts && !@connection.contacts_access?
  end

  # Returns a notice describing both options. Contacts stay as they are until Google grants permission.
  def apply
    sync_contacts = contacts_choice
    contacts_changed = @connection.sync_contacts? != sync_contacts
    GoogleContactCleanup.retire(@connection) do
      @connection.update!(sync_calendar: @sync_calendar, sync_contacts: sync_contacts)
    end
    program_id = @connection.program_id
    @sync_calendar ? GoogleCalendarSync.reconcile([program_id]) : GoogleCalendarSync.withdraw(program_id)
    GoogleContact.enqueue_program(@connection.program) if contacts_changed
    [I18n.t(@sync_calendar ? 'google_calendar.calendar_on' : 'google_calendar.calendar_off'),
     I18n.t(sync_contacts ? 'google_calendar.contacts_on' : 'google_calendar.contacts_off')].join(' ')
  end

  private

  def contacts_choice
    authorization_required? ? @connection.sync_contacts? : @sync_contacts
  end
end
