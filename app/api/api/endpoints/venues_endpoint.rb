# frozen_string_literal: true

module Api
  module Endpoints
    class VenuesEndpoint < Grape::API
      extend Resources

      scoped_resource :venues, item: Presenters::VenuePresenter,
                               index: { page: Presenters::VenuesPresenter, order: { name: :asc } },
                               description: 'Venues you coordinate or whose programs you manage, by name' do |user|
        Venue.where(:id.in => Venue.coordinated_by(user).distinct(:_id) + Program.managed_by(user).distinct(:venue_id))
      end
    end
  end
end
