# frozen_string_literal: true

class GoogleSyncsController < ApplicationController
  before_action :require_authentication
  before_action :find_program

  def show
    @connection = GoogleCalendarConnection.where(program_id: @program.id).first
    @pending_count = GoogleCalendarSync.where(program_id: @program.id, :due_at.ne => nil).count
    @pending_contacts = GoogleContact.where(google_account_id: @connection&.google_account_id, :due_at.ne => nil,
                                            attempts: 0).count
    @contact_failures = GoogleContact.failures([@program])
    @failed_users = User.in(id: @contact_failures.keys).order_by(name: 1).to_a
  end

  def create
    attributes = params.expect(google_sync: %i[calendar_id private_calendar sync_contacts])
    calendar_id = attributes[:calendar_id].to_s.strip
    error = connection_error(calendar_id, attributes[:private_calendar])
    return redirect_to program_google_sync_path(@program), alert: t("google_calendar.#{error}") if error

    authorize_calendar(calendar_id, contacts: attributes[:sync_contacts] == '1')
  end

  def update
    connection = GoogleCalendarConnection.where(program_id: @program.id, enabled: true).first
    alert = t('google_calendar.not_connected')
    return redirect_to program_google_sync_path(@program), alert: alert unless connection

    update = GoogleSyncOptionsUpdate.new(connection, **sync_options)
    notice = update.apply
    return authorize_calendar(connection.calendar_id, contacts: true) if update.authorization_required?

    redirect_to program_google_sync_path(@program), notice: notice
  end

  def destroy
    connection = GoogleCalendarConnection.where(program_id: @program.id).first
    if connection
      GoogleContactCleanup.retire(connection) do
        connection.update!(enabled: false, encrypted_refresh_token: nil)
      end
    end
    redirect_to program_google_sync_path(@program), notice: t('google_calendar.disconnected')
  end

  private

  def sync_options
    options = params.expect(google_sync: %i[sync_calendar sync_contacts])
    { sync_calendar: options[:sync_calendar] == '1', sync_contacts: options[:sync_contacts] == '1' }
  end

  def connection_error(calendar_id, confirmed)
    return 'unavailable' unless GoogleCalendarConnection.configured?
    return 'private_required' unless confirmed == '1' && calendar_id.present? && calendar_id.length <= 254

    connection = GoogleCalendarConnection.where(program_id: @program.id, enabled: true).first
    'disconnect_first' if connection && connection.calendar_id != calendar_id
  end

  def authorize_calendar(calendar_id, contacts: false)
    state = SecureRandom.hex(32)
    session[:google_calendar_oauth] = {
      state: state, program_id: @program.id.to_s, user_id: current_user.id.to_s,
      calendar_id: calendar_id, sync_contacts: contacts, expires_at: 10.minutes.from_now.to_i
    }
    url = GoogleCalendarConnection.credentials.authorization_uri(
      access_type: 'offline', prompt: 'consent', state: state
    )
    redirect_to url.to_s, allow_other_host: true
  end

  def find_program
    @program = Program.managed_by(current_user).find(params.expect(:program_id))
  end
end
