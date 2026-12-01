# frozen_string_literal: true

# Something the system did on its own that administrators may need to know about, such as a Google sync failure.
# Messages are safe classifications, never provider error text, which may contain contacts or tokens.
class SystemEvent
  include Mongoid::Document
  include Mongoid::Timestamps::Created

  LEVELS = %w[info error].freeze
  RETENTION = 90.days

  field :level, type: String
  field :kind, type: String
  field :message, type: String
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

  def self.error(kind, **attributes)
    create!(level: 'error', kind: kind, **attributes)
  end

  # Records a job's first failure. A recurring job that keeps failing is a new job each run, so the same failure is
  # recorded at most once an hour.
  def self.job_failed(job_class, error_class)
    message = "#{job_class}: #{error_class}"
    return if errors.exists?(kind: 'job_failed', message: message, :created_at.gt => 1.hour.ago)

    error('job_failed', message: message)
  end

  def error?
    level == 'error'
  end

  def description
    I18n.t("system_events.#{kind}", default: kind.humanize)
  end
end
