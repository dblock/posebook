# frozen_string_literal: true

module Api
  module Presenters
    # A CursorPage of resources embedded under one relation, with first, next, and prev links instead of page numbers.
    # Links repeat the request path, so one page presenter serves nested collections such as a program's participants.
    class Page < Base
      def self.items(presenter, as:)
        collection :records, as:, embedded: true, decorator: presenter, documentation: { desc: as.to_s.humanize }
      end

      link(:self) { |opts| page_url(opts, represented.cursor) }
      link(:first) { |opts| page_url(opts, nil) }
      link(:next) { |opts| page_url(opts, represented.next_cursor) if represented.next_cursor }
      link(:prev) { |opts| page_url(opts, represented.previous_cursor) if represented.previous_cursor }

      private

      def page_url(opts, cursor) = api_url(opts, opts[:env]['PATH_INFO'], cursor:)
    end
  end
end
