# frozen_string_literal: true

module Api
  module Presenters
    # A CursorPage of resources embedded under one relation, with first, next, and prev links instead of page numbers.
    class Page < Base
      class << self
        attr_reader :path

        def items(presenter, as:, path:)
          @path = path
          collection :records, as:, embedded: true, decorator: presenter, documentation: { desc: as.to_s.humanize }
        end
      end

      link(:self) { |opts| api_url(opts, self.class.path, cursor: represented.cursor) }
      link(:first) { |opts| api_url(opts, self.class.path) }
      link(:next) { |opts| page_link(opts, represented.next_cursor) }
      link(:prev) { |opts| page_link(opts, represented.previous_cursor) }

      private

      def page_link(opts, cursor)
        api_url(opts, self.class.path, cursor:) if cursor
      end
    end
  end
end
