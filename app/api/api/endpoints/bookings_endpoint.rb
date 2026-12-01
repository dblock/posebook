# frozen_string_literal: true

module Api
  module Endpoints
    class BookingsEndpoint < Grape::API
      # Bookings ending after as_of, soonest first; ones ending by then, newest first; or all, newest first. A fixed
      # as_of in page links keeps the filter, and so its cursors, the same from page to page.
      FILTERS = proc do
        optional :when, type: String, values: %w[upcoming past all], default: 'upcoming',
                        desc: 'Upcoming: confirmed, ending after as_of, soonest first. Past: ended, newest first.'
        optional :as_of, type: Time, default: -> { Time.current.floor }, desc: 'When upcoming starts; now by default.'
      end

      ORDER = lambda do |bookings|
        case params[:when]
        when 'upcoming' then bookings.where(status: 'confirmed', :ends_at.gt => params[:as_of]).order_by(ends_at: :asc)
        when 'past' then bookings.where(:ends_at.lte => params[:as_of]).order_by(ends_at: :desc)
        else bookings.order_by(ends_at: :desc)
        end
      end

      namespace 'programs/:program_id' do
        extend Resources

        params { requires :program_id, type: String, desc: 'Program ID or slug.' }
        scoped_resource :bookings, item: Presenters::BookingPresenter,
                                   index: { page: Presenters::BookingsPresenter, filters: FILTERS, order: ORDER },
                                   description: 'Bookings of a program you manage, upcoming by default' do |user|
          Program.managed_by(user).find(params[:program_id]).bookings
        end
      end
    end
  end
end
