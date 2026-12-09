# frozen_string_literal: true

class BackgroundWorker
  class SchedulePlugin < Delayed::Plugin
    callbacks do |lifecycle|
      lifecycle.before(:loop) { |_worker| BackgroundWorker.tick }
      # Logs only the exception class: error messages may name contacts, and logs leave the database.
      lifecycle.after(:perform) do |_worker, job|
        error = job.last_error&.split(': ', 2)&.first || 'none'
        Rails.logger.info("Background job #{job.id}: attempts=#{job.attempts}, error=#{error}")
      end
    end
  end

  # Work done before each batch: schedule due recurring jobs, then deliver due Google outbox entries.
  def self.tick
    RecurringJobSchedule.enqueue_due
    GoogleOutboxDrain.run
  end

  def self.build(options = {})
    Delayed::Worker.plugins |= [SchedulePlugin]
    Delayed::Worker.new(options)
  end
end
