# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleOutbox, :aggregate_failures, :database do
  include ActiveSupport::Testing::TimeHelpers

  let(:account) { "account-#{SecureRandom.hex(4)}" }
  let(:user_id) { BSON::ObjectId.new }
  let(:poll) { { GoogleContactSyncJob: 5.minutes } }

  around do |example|
    previous = Delayed::Worker.queues
    Delayed::Worker.queues = ['calendar']
    travel_to(Time.utc(2026, 11, 14, 15)) { example.run }
  ensure
    Delayed::Worker.queues = previous
  end

  after do
    GoogleContact.where(google_account_id: account).delete_all
    QueuedJob.where(queue: 'calendar').delete_all
    RecurringJobSchedule.where(:id.in => [GoogleContactSyncJob.name, GoogleCalendarSyncJob.name]).delete_all
  end

  def worker
    BackgroundWorker.build(queues: ['calendar']).tap { |instance| instance.name = SecureRandom.uuid }
  end

  def poll_schedule(schedules = poll) = RecurringJobSchedule.enqueue_due(schedules)
  def queued = QueuedJob.where(queue: 'calendar').count

  # An entry that already has a Google contact but no connected account, so every delivery fails and retries.
  def enqueue_failing(id)
    GoogleContact.enqueue(account, id)
    GoogleContact.where(google_account_id: account, user_id: id).set(resource_name: "people/#{id}")
  end

  def next_run_at = RecurringJobSchedule.find(GoogleContactSyncJob.name).next_run_at

  it 'runs the job for a write without waiting for the poll interval' do
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    expect(next_run_at).to eq(5.minutes.from_now)
    poll_schedule
    expect(queued).to eq(0)
    enqueue_failing(user_id)
    poll_schedule
    expect(queued).to eq(1)
    expect(worker.work_off).to eq([1, 0])
    expect(GoogleContact.find_by(google_account_id: account, user_id: user_id)).to have_attributes(attempts: 1)
  end

  it 'wakes a failed entry at its backed-off time rather than at the next poll' do
    enqueue_failing(user_id)
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    entry = GoogleContact.find_by(google_account_id: account, user_id: user_id)
    expect(entry.due_at).to eq(1.minute.from_now)
    expect(next_run_at).to eq(entry.due_at)
    travel 59.seconds
    poll_schedule
    expect(queued).to eq(0)
    travel 1.second
    poll_schedule
    expect(queued).to eq(1)
    expect(worker.work_off).to eq([1, 0])
    expect(entry.reload.attempts).to eq(2)
  end

  it 'queues one job for a burst of writes' do
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    10.times { GoogleContact.enqueue(account, BSON::ObjectId.new) }
    2.times { poll_schedule }
    expect(queued).to eq(1)
  end

  it 'does not lose a write that arrives while the job is queued or running' do
    poll_schedule
    expect(queued).to eq(1)
    GoogleContact.enqueue(account, user_id)
    poll_schedule
    expect(queued).to eq(1)
    late = BSON::ObjectId.new
    allow(GoogleContact).to receive(:process_next).and_wrap_original do |original|
      GoogleContact.enqueue(account, late) unless GoogleContact.exists?(user_id: late)
      original.call
    end
    expect(worker.work_off).to eq([1, 0])
    expect(next_run_at).to be <= Time.current
    poll_schedule
    expect(queued).to eq(1)
  end

  it 'wakes for the earliest entry still waiting after a run' do
    first = BSON::ObjectId.new
    enqueue_failing(first)
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    travel 10.seconds
    enqueue_failing(user_id)
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    second = GoogleContact.find_by(user_id: user_id).due_at
    expect(second).to eq(1.minute.from_now)
    travel_to(GoogleContact.find_by(user_id: first).due_at)
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    expect(next_run_at).to eq(second)
  end

  it 'does not wake the job when the writer transaction rolls back' do
    poll_schedule
    expect(worker.work_off).to eq([1, 0])
    expect do
      GoogleContact.with_session do |session|
        session.with_transaction do
          GoogleContact.enqueue(account, user_id, session: session)
          raise 'Roll back'
        end
      end
    end.to raise_error('Roll back')
    expect(next_run_at).to eq(5.minutes.from_now)
    expect(GoogleContact.where(google_account_id: account)).to be_empty
  end

  it 'wakes the job in the writer transaction and creates a missing schedule' do
    GoogleContact.with_session do |session|
      session.with_transaction { GoogleContact.enqueue(account, user_id, session: session) }
    end
    expect(next_run_at).to eq(Time.current)
  end

  describe 'polling without writes in one hour' do
    def runs(schedules)
      count = 0
      allow(GoogleContact).to receive(:process_next) do
        count += 1
        nil
      end
      allow(GoogleContactCleanup).to receive(:process_all)
      720.times do
        RecurringJobSchedule.enqueue_due(schedules)
        worker.work_off
        travel 5.seconds
      end
      count
    end

    it 'runs the job about twelve times instead of 720' do
      expect(runs(GoogleContactSyncJob: 5.seconds)).to eq(720)
      RecurringJobSchedule.where(id: GoogleContactSyncJob.name).delete_all
      expect(runs(Rails.application.config.x.recurring_jobs.slice(:GoogleContactSyncJob))).to eq(12)
    end
  end
end
