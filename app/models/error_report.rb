# frozen_string_literal: true

# Readable summaries of failures for system events and delivery records, and their reports to New Relic. Provider
# messages can quote credentials, so token-shaped strings and secret parameters are replaced before anything is stored
# or reported; contact details are kept, since only the program's coordinators and system admins see them.
module ErrorReport
  LIMIT = 1000
  FRAMES = 100
  FILTERED = '[FILTERED]'
  TOKENS = [
    /\bya29\.[\w.-]+/, %r{\b1//[\w.-]+}, /\bAIza[\w-]{35}/, /\b#{ApiToken::PREFIX}\w+/o, /\bBearer\s+\S+/i
  ].freeze
  SECRET_PARAMETERS = /\b(access_token|refresh_token|id_token|client_secret|api_key|key|token|password|secret|
                          assertion)\b(["']?\s*[:=]\s*["']?)[^\s"'&,;}]+/ix

  module_function

  # "Class: message", or a message given as text, redacted and truncated.
  def summary(error)
    return redact(error.to_s).truncate(LIMIT) unless error.is_a?(Exception)

    message = redact(error.message.to_s.strip)
    (message.empty? || message == error.class.name ? error.class.name : "#{error.class.name}: #{message}")
      .truncate(LIMIT)
  end

  # Reports every failed attempt, retried or not, as a copy of the exception with the same class and backtrace and a
  # redacted message. Failure reasons given as text are not exceptions and are not reported.
  def notify(error)
    NewRelic::Agent.notice_error(error.exception(redact(error.message.to_s))) if error.is_a?(Exception)
  end

  def backtrace(error)
    error.backtrace&.first(FRAMES) if error.is_a?(Exception)
  end

  def redact(text)
    TOKENS.reduce(text) { |redacted, pattern| redacted.gsub(pattern, FILTERED) }
          .gsub(SECRET_PARAMETERS) { "#{::Regexp.last_match(1)}#{::Regexp.last_match(2)}#{FILTERED}" }
  end
end
