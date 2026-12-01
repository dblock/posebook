# frozen_string_literal: true

module Api
  module Presenters
    # A cursor page of a managed program's bookings.
    class BookingsPresenter < Page
      items BookingPresenter, as: :bookings
    end
  end
end
