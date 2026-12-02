# frozen_string_literal: true

module Api
  module Endpoints
    class VenuesEndpoint < Grape::API
      extend Resources

      # Programs at coordinated venues are already covered, so only directly coordinated programs add venues.
      def self.records(user)
        return Venue.all if user.system_admin?

        venues = VenueMembership.coordinators.where(user_id: user.id).distinct(:venue_id)
        programs = ProgramMembership.coordinators.where(user_id: user.id).distinct(:program_id)
        Venue.where(:id.in => venues + Program.where(:id.in => programs).distinct(:venue_id))
      end

      scoped_resource :venues, item: Presenters::VenuePresenter,
                               index: { page: Presenters::VenuesPresenter, order: { name: :asc } },
                               description: 'Venues you coordinate or whose programs you manage, by name' do |user|
        VenuesEndpoint.records(user)
      end
    end
  end
end
