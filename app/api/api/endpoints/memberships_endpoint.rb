# frozen_string_literal: true

module Api
  module Endpoints
    class MembershipsEndpoint < Grape::API
      FILTERS = proc do
        optional :role, type: String, values: ProgramMembership::ROLES, desc: 'Only memberships with this role.'
      end

      ORDER = lambda do |memberships|
        memberships = memberships.where(roles: params[:role]) if params[:role]
        memberships.order_by(created_at: :asc)
      end

      namespace 'programs/:program_id' do
        extend Resources

        params { requires :program_id, type: String, desc: 'Program ID or slug.' }
        scoped_resource :memberships, item: Presenters::ProgramMembershipPresenter,
                                      index: { page: Presenters::ProgramMembershipsPresenter, filters: FILTERS,
                                               order: ORDER },
                                      description: 'Memberships of a program you manage, by joining date' do |user|
          Program.managed_by(user).find(params[:program_id]).memberships
        end
      end
    end
  end
end
