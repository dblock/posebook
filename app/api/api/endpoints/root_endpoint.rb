# frozen_string_literal: true

module Api
  module Endpoints
    # GET /api
    class RootEndpoint < Grape::API
      desc 'Links to every top-level resource.'
      get do
        present self, with: Presenters::RootPresenter
      end
    end
  end
end
