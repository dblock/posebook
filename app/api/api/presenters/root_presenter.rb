# frozen_string_literal: true

module Api
  module Presenters
    # The API entry point: links to every top-level resource so clients never build URLs.
    class RootPresenter < Base
      link(:self) { |opts| api_url(opts, '') }
      link(:current_user) { |opts| api_url(opts, '/current_user') }
      link(:programs) { |opts| api_url(opts, '/programs') }
      link(:program) { |opts| { href: "#{api_url(opts, '/programs')}/{id}", templated: true } }
      link(:venues) { |opts| api_url(opts, '/venues') }
      link(:venue) { |opts| { href: "#{api_url(opts, '/venues')}/{id}", templated: true } }
      link(:user) { |opts| { href: "#{api_url(opts, '/users')}/{id}", templated: true } }
      link(:docs) { |opts| api_url(opts, '/docs') }
    end
  end
end
