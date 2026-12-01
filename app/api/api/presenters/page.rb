# frozen_string_literal: true

module Api
  module Presenters
    # A CursorPage of resources embedded under one relation, with first, next, and prev links instead of page numbers.
    # Links repeat the request path, so one page presenter serves nested collections such as a program's participants,
    # and the index's filter values, with times to the millisecond so that cursors still match the filtered records.
    class Page < Base
      QUERY = 'api.page.query'

      # Every record on one page, for small embedded collections such as a person's photos.
      Whole = ::Data.define(:records) do
        def cursor = nil
        def next_cursor = nil
        def previous_cursor = nil
      end

      def self.items(presenter, as:)
        collection :records, as:, embedded: true, decorator: presenter, documentation: { desc: as.to_s.humanize }
      end

      link(:self) { |opts| page_url(opts, represented.cursor) }
      link(:first) { |opts| page_url(opts, nil) }
      link(:next) { |opts| page_url(opts, represented.next_cursor) if represented.next_cursor }
      link(:prev) { |opts| page_url(opts, represented.previous_cursor) if represented.previous_cursor }

      private

      def page_url(opts, cursor)
        query = opts[:env].fetch(QUERY, {}).to_h { |key, value| [key.to_sym, value.try(:iso8601, 3) || value] }
        api_url(opts, opts[:env]['PATH_INFO'], **query, cursor:)
      end
    end
  end
end
