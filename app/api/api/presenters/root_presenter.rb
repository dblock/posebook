# frozen_string_literal: true

module Api
  module Presenters
    # The API entry point: links to every top-level resource so clients never build URLs.
    class RootPresenter < Base
      link(:self) { |opts| api_url(opts, '') }
      link(:user) { |opts| api_url(opts, '/user') }
      link(:programs) { |opts| api_url(opts, '/programs') }
      link(:program) { |opts| { href: "#{api_url(opts, '/programs')}/{id}", templated: true } }
      link(:venues) { |opts| api_url(opts, '/venues') }
      link(:venue) { |opts| { href: "#{api_url(opts, '/venues')}/{id}", templated: true } }
      link(:person) { |opts| { href: "#{api_url(opts, '/people')}/{id}", templated: true } }
      link(:docs) { |opts| api_url(opts, '/docs') }
    end
  end
end
