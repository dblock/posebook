# frozen_string_literal: true

class QueuedJob < Delayed::Backend::Mongoid::Job
  field :active_job_id, type: String
  index({ active_job_id: 1 })

  def error=(exception)
    super
    return unless exception

    self.last_error = ErrorReport.summary(exception)
    ErrorReport.notify(exception)
    SystemEvent.job_failed(job_class_name, exception) if attempts.zero?
  end

  private

  def job_class_name
    payload_object.try(:job_data)&.fetch('job_class', nil) || payload_object.class.name
  rescue Delayed::DeserializationError
    'Unknown job'
  end
end
