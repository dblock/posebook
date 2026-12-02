# frozen_string_literal: true

# Personal API tokens on Profile > API. A new token's secret is rendered once in the create response, never
# stored or redirected through the session, so the page is never cached.
class ApiTokensController < ApplicationController
  before_action :require_authentication
  before_action -> { @user = current_user }

  def create
    response.headers['Cache-Control'] = 'private, no-store'
    @api_token = ApiToken.new(user: @user, **params.expect(api_token: [:name]))
    status = @api_token.save ? :created : :unprocessable_content
    render 'profiles/api', status:
  end

  def destroy
    ApiToken.for_user(@user).find(params.expect(:id)).destroy
    redirect_to api_profile_path, notice: t('api_tokens.revoked')
  end
end
