# frozen_string_literal: true

module BookingNotificationsHelper
  # A URL ends before quotes, an escaped quote, and trailing sentence punctuation.
  URL_PATTERN = %r{(https?://(?:(?!&quot;|&\#39;)[^\s<>"'])*(?:(?!&quot;|&\#39;)[^\s<>"'.,;:!?)]))}
  def booking_notification_body(text)
    parts = text.split(URL_PATTERN).map do |part|
      part.match?(%r{\Ahttps?://}) ? link_to(part, part) : part
    end
    simple_format(safe_join(parts))
  end
end
