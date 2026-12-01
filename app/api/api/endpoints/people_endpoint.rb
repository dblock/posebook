# frozen_string_literal: true

module Api
  module Endpoints
    class PeopleEndpoint < Grape::API
      extend Resources

      # The person with the given ID if they take part in a program the user manages, checked without listing everyone.
      def self.records(user, id)
        programs = Program.managed_by(user).distinct(:_id)
        linked = ProgramMembership.participants.exists?(:program_id.in => programs, user_id: id)
        linked ? User.where(id:) : User.none
      end

      scoped_resource :people, item: Presenters::PersonPresenter,
                               description: 'Participants of programs you manage' do |user|
        PeopleEndpoint.records(user, params[:id])
      end
    end
  end
end
