# frozen_string_literal: true

module Api
  module Endpoints
    # GET /api/user
    class UserEndpoint < Grape::API
      desc "The token's account.", success: Presenters::UserPresenter
      get :user do
        present current_user, with: Presenters::UserPresenter
      end
    end
  end
end
