# frozen_string_literal: true

module Api
  module Endpoints
    # GET /api/current_user redirects to the token's user; GET /api/users/:id serves that user and the people who take
    # part in or booked programs it manages.
    class UsersEndpoint < Grape::API
      extend Resources

      # The user with the given ID, if it is the token's user or takes part in or booked a program the user manages.
      def self.records(user, id)
        return User.where(id: user.id) if id == user.id.to_s

        programs = Program.managed_by(user).distinct(:_id)
        linked = ProgramMembership.participants.exists?(:program_id.in => programs, user_id: id) ||
                 Booking.exists?(:program_id.in => programs, user_id: id)
        linked ? User.where(id:) : User.none
      end

      desc "Redirects to the token's user."
      get :current_user do
        url = Links.api(env, "/users/#{current_user.id}")
        redirect url, body: { _links: { user: { href: url } } }
      end

      scoped_resource :users, item: Presenters::UserPresenter,
                              description: 'Users: you and people in programs you manage, current or booked' do |user|
        UsersEndpoint.records(user, params[:id])
      end
    end
  end
end
