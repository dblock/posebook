# frozen_string_literal: true

module Admin
  class EventsController < ApplicationController
    LEVELS = %w[all error].freeze

    before_action :require_authentication
    before_action :require_system_admin
    before_action -> { response.headers['Cache-Control'] = 'private, no-store' }

    def index
      @level = params[:level].presence || 'all'
      return head :bad_request unless LEVELS.include?(@level)

      events = @level == 'error' ? SystemEvent.errors : SystemEvent.all
      @pagination = CursorPage.new(events.includes(:user, :program).order_by(created_at: :desc),
                                   cursor: params[:cursor])
      @events = @pagination.records
    end
  end
end
