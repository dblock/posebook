# frozen_string_literal: true

module Api
  module Endpoints
    class ParticipantsEndpoint < Grape::API
      namespace 'programs/:program_id' do
        extend Resources

        params { requires :program_id, type: String, desc: 'Program ID or slug.' }
        scoped_resource :participants, item: Presenters::ParticipantPresenter,
                                       index: { page: Presenters::ParticipantsPresenter, order: { created_at: :asc } },
                                       description: 'Participants of a program you manage, by joining date' do |user|
          Program.managed_by(user).find(params[:program_id]).memberships.participants
        end
      end
    end
  end
end
