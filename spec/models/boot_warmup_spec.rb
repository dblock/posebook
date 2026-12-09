# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BootWarmup, :aggregate_failures, :database do
  let(:program) { create_program }
  let(:requests) { [] }

  let(:client) { Rack::MockRequest.new(Rails.application) }

  before do
    allow(Rack::MockRequest).to receive(:new).and_return(client)
    allow(client).to receive(:get).and_wrap_original do |original, path, env|
      original.call(path, env).tap { |response| requests << [path, response.status] }
    end
  end

  it 'renders public pages, including the first venue and program, without errors' do
    program

    result = described_class.call(host: 'www.example.com')

    paths = requests.map(&:first)
    expect(paths).to include('/', '/venues', "/venues/#{program.venue.to_param}",
                             "/programs/#{program.to_param}", "/programs/#{program.to_param}/calendar")
    expect(requests.map(&:last)).to all(be < 500)
    expect(result.requested).to eq(requests.size)
    expect(result.failed).to eq(0)
  end

  it 'warms the static pages when there is no data' do
    result = described_class.call(host: 'www.example.com')

    expect(requests.map(&:first)).to eq(described_class::STATIC_PATHS)
    expect(result.failed).to eq(0)
  end

  it 'counts failing pages without raising' do
    allow(client).to receive(:get).with('/venues', anything).and_raise(StandardError, 'boom')
    allow(Rails.logger).to receive(:warn)

    result = described_class.call(host: 'www.example.com')

    expect(result.failed).to eq(1)
    expect(result.requested).to eq(described_class::STATIC_PATHS.size)
    expect(Rails.logger).to have_received(:warn).with('Boot warm-up failed for /venues: StandardError.')
  end

  it 'stops requesting pages once the time budget is spent' do
    result = described_class.call(budget: -1, host: 'www.example.com')

    expect(requests).to be_empty
    expect(result.requested).to eq(0)
  end

  it 'does not trace warm-up requests in New Relic' do
    allow(NewRelic::Agent).to receive(:disable_all_tracing).and_call_original

    described_class.call(host: 'www.example.com')

    expect(NewRelic::Agent).to have_received(:disable_all_tracing).exactly(described_class::STATIC_PATHS.size).times
  end
end
