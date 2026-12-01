# frozen_string_literal: true

# Decides which Posebook labels a person should carry in one Google account. Connections whose coordinator lost
# access hold their labels unchanged until access returns or someone reconnects.
class GoogleContactRoster
  def self.member_ids(program)
    program.memberships.in(roles: ProgramMembership::ROLES).distinct(:user_id) |
      program.venue.memberships.coordinators.distinct(:user_id)
  end

  def initialize(google_account_id, user)
    @google_account_id = google_account_id
    @user = user
  end

  def connections
    @connections ||= GoogleCalendarConnection.with_contacts_access.where(google_account_id: @google_account_id)
                                             .includes(:program, :connected_by).to_a
  end

  # A cleanup's credentials can remove contacts after the account's last connection is gone.
  def credentials
    connections.find(&:authorized?) || GoogleContactCleanup.where(google_account_id: @google_account_id).first
  end

  # Pairs of program and label kind for each authorized connection that syncs contacts.
  def labels
    @labels ||= connections.select { |connection| connection.sync_contacts? && connection.authorized? }
                           .flat_map { |connection| kinds(connection).map { |kind| [connection.program, kind] } }
  end

  # Applied labels of programs whose connecting coordinator lost access, which stay until access is settled.
  def held_label_ids(applied)
    programs = connections.select(&:sync_contacts?).reject(&:authorized?).map(&:program_id)
    GoogleContactLabel.in(id: applied, program_id: programs).distinct(:_id)
  end

  private

  def kinds(connection)
    return [] if @user.nil? || !@user.active? || @user.id == connection.connected_by_id

    program = connection.program
    return %w[program coordinators] if coordinator?(program)

    program.memberships.participants.exists?(user_id: @user.id) ? %w[program] : []
  end

  def coordinator?(program)
    program.memberships.coordinators.exists?(user_id: @user.id) ||
      program.venue.memberships.coordinators.exists?(user_id: @user.id)
  end
end
