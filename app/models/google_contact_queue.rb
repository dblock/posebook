# frozen_string_literal: true

# Queues Google Contacts updates for changes that affect contacts. Writes join the caller's MongoDB transaction when
# there is one, so a rolled-back change queues nothing and a committed change is never processed before it is visible.
module GoogleContactQueue
  PROFILE_FIELDS = %w[name gender email phone display_name instagram_handle active primary_profile_photo_id].freeze

  module_function

  # A person's profile or photos changed: update every contact Posebook keeps for them, and add them where their
  # programs sync contacts.
  def user(user_id)
    programs = ProgramMembership.where(user_id: user_id, :roles.in => ProgramMembership::ROLES).distinct(:program_id) |
               venue_programs(VenueMembership.coordinators.where(user_id: user_id).distinct(:venue_id))
    accounts = GoogleContact.where(user_id: user_id).distinct(:google_account_id) | accounts(programs)
    accounts.each { |account| GoogleContact.enqueue(account, user_id, session: session) }
  end

  # A person's program or venue role changed. When they connected one of those programs, the program's roster may
  # also gain or lose its labels, because the connection's authority changed.
  def membership(user_id, program_ids)
    connections(program_ids).each do |connection|
      if connection.connected_by_id == user_id
        program(connection.program)
      else
        GoogleContact.enqueue(connection.google_account_id, user_id, session: session)
      end
    end
  end

  def venue_membership(user_id, venue_id)
    membership(user_id, venue_programs([venue_id]))
  end

  # A program's label name or roster changed.
  def program(program)
    GoogleContact.enqueue_program(program, session: session)
  end

  def accounts(program_ids)
    connections(program_ids).map(&:google_account_id).uniq
  end

  def connections(program_ids)
    GoogleCalendarConnection.with_contacts_access.where(sync_contacts: true, :program_id.in => program_ids)
  end

  def venue_programs(venue_ids)
    Program.where(:venue_id.in => venue_ids).distinct(:_id)
  end

  def session
    Mongoid::Threaded.get_session(client: GoogleContact.mongo_client)
  end
end
