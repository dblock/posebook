# frozen_string_literal: true

# Personal API tokens on Profile > Security. A new token's secret is rendered once in the create response, never
# stored or redirected through the session, so the page is never cached.
class ApiTokensController < ApplicationController
  before_action :require_authentication
  before_action -> { @user = current_user }

  def create
    response.headers['Cache-Control'] = 'private, no-store'
    @api_token = ApiToken.new(user: @user, **params.expect(api_token: %i[name access]))
    status = @api_token.save ? :created : :unprocessable_content
    render 'profiles/security', status:
  end

  def destroy
    ApiToken.for_user(@user).find(params.expect(:id)).destroy
    redirect_to security_profile_path(anchor: 'api-tokens'), notice: t('api_tokens.revoked')
  end
end
