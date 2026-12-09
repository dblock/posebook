# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Missing pages', :aggregate_failures, :database, type: :request do
  def handled_requests(&)
    events = []
    callback = ->(*args) { events << ActiveSupport::Notifications::Event.new(*args).payload }
    ActiveSupport::Notifications.subscribed(callback, 'process_action.action_controller', &)
    events
  end

  it 'answers a missing program with a 404 without raising a document error' do
    events = handled_requests { get '/programs/missing-program%22' }
    expect(response).to have_http_status(:not_found)
    expect(events.pluck(:exception)).to eq([nil])
  end

  it 'serves an apple touch icon and links to it' do
    expect(Rails.public_path.join('apple-touch-icon.png')).to exist
    create_user
    get root_path
    expect(response.body).to include('rel="apple-touch-icon"')
  end
end
