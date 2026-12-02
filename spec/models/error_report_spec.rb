# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ErrorReport, :aggregate_failures do
  it 'summarizes exceptions as their class and message' do
    expect(described_class.summary(Google::Apis::ClientError.new('Invalid contact.')))
      .to eq("#{Google::Apis::ClientError}: Invalid contact.")
    expect(described_class.summary(RuntimeError.new(''))).to eq(RuntimeError.name)
    expect(described_class.summary(Google::Apis::ServerError.new(nil))).to eq(Google::Apis::ServerError.name)
    expect(described_class.summary('organizer access required')).to eq('organizer access required')
  end

  it 'replaces credentials and keeps contact details' do
    google_key = "#{%w[A I z a].join}#{'k' * 35}"
    message = 'invalid ya29.access-secret and 1//refresh-secret for model@example.test, Bearer bearer-secret, ' \
              "#{google_key}, " \
              "#{ApiToken::PREFIX}personal, refresh_token=refresh-value&client_secret: \"client-value\", " \
              'password=password-value, {"error": {"code": 401}}'
    summary = described_class.summary(Signet::AuthorizationError.new(message))
    expect(summary).to include('model@example.test', '"code": 401', 'refresh_token=[FILTERED]',
                               'client_secret: "[FILTERED]"', 'password=[FILTERED]')
    expect(summary).not_to include('access-secret', 'refresh-secret', 'bearer-secret', google_key, 'personal',
                                   'refresh-value', 'client-value', 'password-value')
  end

  it 'reports redacted copies of exceptions to New Relic and leaves the original untouched' do
    allow(NewRelic::Agent).to receive(:notice_error)
    error = Google::Apis::ServerError.new('Unavailable for model@example.test token=abc123', status_code: 503)
    error.set_backtrace(['app/models/google_contact.rb:85'])
    described_class.notify(error)
    described_class.notify('organizer access required')
    expect(NewRelic::Agent).to have_received(:notice_error).once.with(
      an_instance_of(Google::Apis::ServerError).and(
        have_attributes(message: 'Unavailable for model@example.test token=[FILTERED]', status_code: 503,
                        backtrace: ['app/models/google_contact.rb:85'])
      )
    )
    expect(error.message).to eq('Unavailable for model@example.test token=abc123')
  end

  it 'truncates long messages and limits stack frames' do
    error = RuntimeError.new('x' * 5000)
    error.set_backtrace(Array.new(500) { |index| "app/models/example.rb:#{index}" })
    expect(described_class.summary(error).length).to eq(ErrorReport::LIMIT)
    expect(described_class.backtrace(error).size).to eq(ErrorReport::FRAMES)
    expect(described_class.backtrace('text')).to be_nil
  end
end
