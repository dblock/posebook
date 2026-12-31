# frozen_string_literal: true

module MarkdownHelper
  MARKDOWN_TAGS = %w[p br strong em del a ul ol li blockquote pre code h1 h2 h3 h4 h5 h6 hr].freeze
  BARE_LINK = %r{\b(?:https?://|www\.)[^\s<>]*[^\s<>.,;:!?)'"\]]|\b[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b}

  def render_markdown(text)
    return if text.blank?

    html = Kramdown::Document.new(text, input: 'Basic', hard_wrap: true, auto_ids: false,
                                        syntax_highlighter: nil, gfm_emojis: false).to_html
    tag.div(sanitize(link_bare_addresses(html), tags: MARKDOWN_TAGS, attributes: %w[href title]),
            class: 'markdown-content')
  end

  private

  def link_bare_addresses(html)
    fragment = Nokogiri::HTML5.fragment(html)
    fragment.xpath('.//text()[not(ancestor::a or ancestor::code)]').each do |node|
      parts = node.text.split(/(#{BARE_LINK})/o)
      next if parts.one?

      links = parts.each_with_index.map { |part, i| i.odd? ? link_to(part, bare_link_url(part)) : part }
      node.replace(safe_join(links))
    end
    fragment.to_html
  end

  def bare_link_url(address)
    return address if address.include?('://')

    address.include?('@') ? "mailto:#{address}" : "//#{address}"
  end
end
