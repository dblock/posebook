# frozen_string_literal: true

module Api
  module Presenters
    # A cursor page of venues the token's user coordinates or hosts programs the user manages.
    class VenuesPresenter < Page
      items VenuePresenter, as: :venues, path: '/venues'
    end
  end
end
