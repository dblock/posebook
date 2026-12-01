# frozen_string_literal: true

module Api
  module Endpoints
    class ProgramsEndpoint < Grape::API
      extend Resources

      scoped_resource :programs, item: Presenters::ProgramPresenter, description: 'Programs you manage, by name',
                                 index: { page: Presenters::ProgramsPresenter, order: { name: :asc } } do |user|
        Program.managed_by(user)
      end
    end
  end
end
