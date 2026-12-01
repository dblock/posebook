# frozen_string_literal: true

class GoogleContactReconcileJob < ApplicationJob
  queue_as :calendar

  def perform
    GoogleContact.reconcile
  end
end
