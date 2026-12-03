# frozen_string_literal: true

module Types
  # Something the system did on its own, as listed on the web's admin Events page.
  class SystemEventType < BaseObject
    exposes SystemEvent

    field :level, String, 'info or error.', null: false
    field :kind, String, 'Such as job_failed.', null: false
    field :description, String, 'As shown on the web.', null: false
    field :message, String, 'Details, with a redacted error summary.'
    field :backtrace, [String], 'Error stack, innermost frame first.'
    field :user, UserType
    field :program, ProgramType
  end
end
