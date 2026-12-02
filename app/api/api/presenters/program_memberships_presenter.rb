# frozen_string_literal: true

module Api
  module Presenters
    # A cursor page of a managed program's memberships, oldest first.
    class ProgramMembershipsPresenter < Page
      items ProgramMembershipPresenter, as: :memberships
    end
  end
end
