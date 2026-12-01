# frozen_string_literal: true

module Api
  module Presenters
    class ProgramsPresenter < Page
      items ProgramPresenter, as: :programs, path: '/programs'
    end
  end
end
