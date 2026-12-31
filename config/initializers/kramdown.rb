# frozen_string_literal: true

require 'kramdown'
require 'kramdown-parser-gfm'

module Kramdown
  module Parser
    # GitHub-flavored Markdown without the kramdown extras that rewrite or hide plain text.
    class Basic < GFM
      SKIPPED = %i[
        table definition_list block_math block_extensions footnote_definition abbrev_definition block_html
        eob_marker footnote_marker inline_math span_extensions span_html smart_quotes typographic_syms
      ].freeze

      def initialize(source, options)
        super
        @block_parsers -= SKIPPED
        @span_parsers -= SKIPPED
      end
    end
  end
end
