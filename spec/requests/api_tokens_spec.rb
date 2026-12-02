# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'API tokens', :aggregate_failures, :database, type: :request do
  let(:user) { create_user }

  def create_token(name: 'Laptop')
    post api_tokens_path, params: { api_token: { name: } }
    ApiToken.for_user(user).first&.then { track_record(it) }
  end

  it 'requires authentication' do
    user
    post api_tokens_path, params: { api_token: { name: 'Laptop' } }
    expect(response).to redirect_to(new_session_path)
    expect(ApiToken.count).to eq(0)
  end

  it 'shows a new secret once, stores only its digest, and never caches the page' do
    sign_in(user)
    token = create_token
    expect(response).to have_http_status(:created)
    expect(response.headers['Cache-Control']).to include('no-store')
    secret = response.parsed_body.at_css('#api_token_secret')['value']
    expect(secret).to start_with('posebook_')
    expect(token.digest).to eq(ApiToken.digest_of(secret))
    expect(token.attributes.values.map(&:to_s)).not_to include(secret)
    expect(response.parsed_body.css('table.api-tokens tbody tr td').map(&:text).first).to eq('Laptop')
    expect(response.parsed_body.at_css('#api_example').text)
      .to include('curl http://www.example.com/graphql', "Authorization: Bearer #{secret}")
    get api_profile_path
    expect(response.body).not_to include(secret)
    expect(response.parsed_body.at_css('#api_example').text).to include('Bearer $POSEBOOK_API_TOKEN')
    expect(response.parsed_body.at_css('#api_token_secret')).to be_nil
  end

  it 'reports invalid tokens and the token limit' do
    sign_in(user)
    create_token(name: '')
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css('[role="alert"]').text).to eq("Name can't be blank")
    ApiToken::LIMIT.times { |i| track_record(ApiToken.create!(user:, name: "Token #{i}")) }
    create_token
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.body).to include('You can have at most 20 API tokens. Revoke one to create another.')
  end

  it "revokes only the user's own tokens" do
    other = track_record(ApiToken.create!(user: create_user, name: 'Other'))
    sign_in(user)
    token = create_token
    delete api_token_path(other)
    expect(response).to have_http_status(:not_found)
    expect(ApiToken.where(id: other.id)).to exist
    delete api_token_path(token)
    expect(response).to redirect_to(api_profile_path)
    expect(ApiToken.where(id: token.id)).not_to exist
    post '/graphql', params: { query: '{ viewer { id } }' }, headers: { 'Authorization' => "Bearer #{token.secret}" }
    expect(response).to have_http_status(:unauthorized)
  end
end
