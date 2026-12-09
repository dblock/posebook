# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BookingNotificationsHelper, :aggregate_failures, type: :helper do
  def links(text)
    Nokogiri::HTML.fragment(helper.booking_notification_body(text)).css('a').pluck('href')
  end

  it 'links a plain URL' do
    expect(links('See https://example.test/programs/life')).to eq(['https://example.test/programs/life'])
  end

  it 'leaves quotes and sentence punctuation outside the link' do
    expect(links('Open "https://example.test/programs/life" now.')).to eq(['https://example.test/programs/life'])
    expect(links('Go to https://example.test/programs/life.')).to eq(['https://example.test/programs/life'])
    expect(links('(https://example.test/programs/life), please')).to eq(['https://example.test/programs/life'])
    expect(links('Open &quot;https://example.test/programs/life&quot; now')).to eq(['https://example.test/programs/life'])
  end
end
