# frozen_string_literal: true

# POST /graphql with a personal API token. Browser sessions never authenticate it, so it needs no CSRF protection.
class GraphqlController < ActionController::API
  def execute
    token = ApiToken.authenticate(request.authorization)
    return unauthorized unless token

    Current.user = token.user
    render json: PosebookSchema.execute(params[:query], variables:, operation_name: params[:operationName],
                                                        context: { current_user: token.user })
  end

  private

  def unauthorized
    response.headers['WWW-Authenticate'] = 'Bearer realm="Posebook"'
    render json: { errors: [{ message: 'A valid API token is required.' }] }, status: :unauthorized
  end

  # Variables arrive as a JSON object, or as a JSON string from form posts.
  def variables
    value = params[:variables]
    value.is_a?(String) ? JSON.parse(value.presence || '{}') : value&.to_unsafe_h
  end
end
