# frozen_string_literal: true

# Something the system did on its own that administrators may need to know about, such as a Google sync failure.
# Errors keep a redacted summary of the exception in `message` and its backtrace; see `ErrorReport`.
class SystemEvent
  include Mongoid::Document
  include Mongoid::Timestamps::Created

  LEVELS = %w[info error].freeze
  RETENTION = 90.days

  field :level, type: String
  field :kind, type: String
  field :message, type: String
  field :backtrace, type: Array
  belongs_to :user, optional: true, inverse_of: nil
  belongs_to :program, optional: true, inverse_of: nil
  index({ created_at: 1 }, expire_after_seconds: RETENTION.to_i)
  index({ level: 1, created_at: -1 })
  validates :level, inclusion: { in: LEVELS }
  validates :kind, presence: true

  scope :errors, -> { where(level: 'error') }

  def self.info(kind, **attributes)
    create!(level: 'info', kind: kind, **attributes)
  end

  # Records an error, with the summary and backtrace of `error` when given an exception or failure text.
  def self.error(kind, error: nil, **attributes)
    attributes = attributes.merge(message: ErrorReport.summary(error), backtrace: ErrorReport.backtrace(error)) if error
    create!(level: 'error', kind: kind, **attributes)
  end

  # Records a job's first failure. A recurring job that keeps failing is a new job each run, so the same failure is
  # recorded at most once an hour per job and exception class.
  def self.job_failed(job_class, exception)
    prefix = "#{job_class}: #{exception.class.name}"
    return if errors.exists?(kind: 'job_failed', message: /\A#{Regexp.escape(prefix)}(:|\z)/,
                             :created_at.gt => 1.hour.ago)

    error('job_failed', message: "#{job_class}: #{ErrorReport.summary(exception)}",
                        backtrace: ErrorReport.backtrace(exception))
  end

  def error?
    level == 'error'
  end

  def description
    I18n.t("system_events.#{kind}", default: kind.humanize)
  end
end
