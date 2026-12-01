# frozen_string_literal: true

module Api
  # Bearer token authentication. Tokens act as their user with the same permissions as the web pages; read tokens
  # may only read. Browser sessions never authenticate API requests, so the API needs no CSRF protection.
  module Authentication
    def authenticate!
      @api_token = ApiToken.authenticate(env['HTTP_AUTHORIZATION'])
      unless @api_token
        error!({ error: 'A valid API token is required.' }, 401, 'WWW-Authenticate' => 'Bearer realm="Posebook"')
      end
      error!({ error: 'This API token is read-only.' }, 403) unless @api_token.allows?(request.request_method)
      Current.user = current_user
    end

    def current_user
      @api_token&.user
    end
  end
end
