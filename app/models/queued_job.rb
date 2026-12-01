# frozen_string_literal: true

class QueuedJob < Delayed::Backend::Mongoid::Job
  field :active_job_id, type: String
  index({ active_job_id: 1 })

  def error=(exception)
    super
    self.last_error = exception.class.name
    SystemEvent.job_failed(job_class_name, last_error) if exception && attempts.zero?
  end

  private

  def job_class_name
    payload_object.try(:job_data)&.fetch('job_class', nil) || payload_object.class.name
  rescue Delayed::DeserializationError
    'Unknown job'
  end
end
