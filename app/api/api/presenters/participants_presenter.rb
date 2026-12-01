# frozen_string_literal: true

module Api
  module Presenters
    # A cursor page of a managed program's participants, oldest membership first.
    class ParticipantsPresenter < Page
      items ParticipantPresenter, as: :participants
    end
  end
end
