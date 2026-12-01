# frozen_string_literal: true

module Api
  module Presenters
    class ProgramsPresenter < Page
      items ProgramPresenter, as: :programs
    end
  end
end
