# frozen_string_literal: true

class BackgroundWorker
  class SchedulePlugin < Delayed::Plugin
    callbacks do |lifecycle|
      lifecycle.before(:loop) { |_worker| RecurringJobSchedule.enqueue_due }
      # Logs only the exception class: error messages may name contacts, and logs leave the database.
      lifecycle.after(:perform) do |_worker, job|
        error = job.last_error&.split(': ', 2)&.first || 'none'
        Rails.logger.info("Background job #{job.id}: attempts=#{job.attempts}, error=#{error}")
      end
    end
  end

  def self.build(options = {})
    Delayed::Worker.plugins |= [SchedulePlugin]
    Delayed::Worker.new(options)
  end
end
