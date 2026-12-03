# frozen_string_literal: true

module Types
  class QueryType < BaseObject
    field :viewer, UserType, "The token's user.", null: false
    paged :programs, ProgramType, 'Programs you manage, by name.'
    field :program, ProgramType, 'A program you manage, by ID or slug.' do
      argument :id, ID
    end
    paged :venues, VenueType, 'Venues you coordinate or whose programs you manage, by name.'
    field :venue, VenueType, 'One of those venues, by ID or slug.' do
      argument :id, ID
    end
    field :user, UserType, 'You, or anyone with a membership or booking in a program you manage.' do
      argument :id, ID
    end
    paged :events, SystemEventType, 'Failed jobs and other system events, latest first; system admins only.' do
      argument :level, String, 'info or error.', required: false
    end

    def viewer = context[:current_user]

    def programs(cursor: nil) = page(managed_programs.includes(:venue).order_by(name: :asc), cursor)

    def program(id:) = managed_programs.find(id)

    def venues(cursor: nil) = page(visible_venues.order_by(name: :asc), cursor)

    def venue(id:) = visible_venues.find(id)

    def user(id:)
      return viewer if id == viewer.id.to_s

      programs = managed_programs.distinct(:_id)
      User.find(id) if ProgramMembership.exists?(:program_id.in => programs, user_id: id) ||
                       Booking.exists?(:program_id.in => programs, user_id: id)
    end

    def events(cursor: nil, level: nil)
      events = viewer.system_admin? ? SystemEvent.includes(:user, :program) : SystemEvent.none
      page((level ? events.where(level:) : events).order_by(created_at: :desc), cursor)
    end

    private

    def managed_programs = Program.managed_by(viewer)

    def visible_venues
      return Venue.all if viewer.system_admin?

      # Programs at coordinated venues are already covered, so only directly coordinated programs add venues.
      programs = ProgramMembership.coordinators.where(user_id: viewer.id).distinct(:program_id)
      Venue.where(:id.in => Venue.coordinated_ids(viewer) + Program.where(:id.in => programs).distinct(:venue_id))
    end
  end
end
