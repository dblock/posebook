# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleOutboxDrain, :aggregate_failures, :database do
  include ActiveSupport::Testing::TimeHelpers

  let(:account) { "account-#{SecureRandom.hex(4)}" }
  let(:user_id) { BSON::ObjectId.new }

  around do |example|
    previous = Delayed::Worker.queues
    Delayed::Worker.queues = []
    travel_to(Time.utc(2026, 11, 14, 15)) { example.run }
  ensure
    Delayed::Worker.queues = previous
  end

  after { GoogleContact.where(google_account_id: account).delete_all }

  # An entry that already has a Google contact but no connected account, so delivery fails and retries.
  def enqueue_failing(id = user_id)
    GoogleContact.enqueue(account, id)
    GoogleContact.where(google_account_id: account, user_id: id).set(resource_name: "people/#{id}")
  end

  def contact = GoogleContact.find_by(google_account_id: account, user_id: user_id)

  it 'delivers due entries without writing a job' do
    enqueue_failing
    expect { described_class.run }.not_to(change(QueuedJob, :count))
    expect(contact).to have_attributes(attempts: 1)
    expect(contact.due_at).to eq(1.minute.from_now)
  end

  it 'leaves an entry alone until it is due again' do
    enqueue_failing
    described_class.run
    travel 59.seconds
    described_class.run
    expect(contact.attempts).to eq(1)
    travel 1.second
    described_class.run
    expect(contact.attempts).to eq(2)
  end

  it 'reads without writing when nothing is due' do
    expect { described_class.run }.not_to(change(QueuedJob, :count))
    expect(GoogleContact.where(google_account_id: account)).to be_empty
  end

  it 'delivers at most 100 entries of each kind per run' do
    calls = 0
    allow(GoogleContact).to receive(:process_next) { (calls += 1) && true }
    allow(GoogleCalendarSync).to receive(:process_next).and_return(nil)
    described_class.run
    expect(calls).to eq(100)
  end

  it 'serves only workers that handle the calendar queue' do
    enqueue_failing
    Delayed::Worker.queues = ['mailers']
    described_class.run
    expect(contact.attempts).to eq(0)
    Delayed::Worker.queues = %w[mailers calendar]
    described_class.run
    expect(contact.attempts).to eq(1)
  end

  it 'reports a failing step and still runs the others' do
    allow(ErrorReport).to receive(:notify)
    allow(GoogleCalendarSync).to receive(:process_next).and_raise('Boom')
    allow(GoogleContactCleanup).to receive(:process_all)
    enqueue_failing
    expect { described_class.run }.not_to raise_error
    expect(ErrorReport).to have_received(:notify).with(an_instance_of(RuntimeError))
    expect(contact.attempts).to eq(1)
    expect(GoogleContactCleanup).to have_received(:process_all)
  end

  it 'no longer registers recurring jobs that poll the outbox' do
    expect(Rails.application.config.x.recurring_jobs.keys).not_to include(:GoogleCalendarSyncJob, :GoogleContactSyncJob)
  end

  it 'runs with the recurring schedule on each worker tick' do
    enqueue_failing
    allow(RecurringJobSchedule).to receive(:enqueue_due)
    BackgroundWorker.tick
    expect(RecurringJobSchedule).to have_received(:enqueue_due)
    expect(contact.attempts).to eq(1)
  end
end
