# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Google Contacts privacy policy', :aggregate_failures, type: :request do
  it 'covers Google Contacts' do
    get privacy_path
    expect(response.parsed_body.css('main h2').map(&:text)).to include('Google Contacts')
    expect(response.parsed_body.at_css('main').text).to include('deletes contacts left without Posebook labels')
  end
end
