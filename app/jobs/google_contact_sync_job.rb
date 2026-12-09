# frozen_string_literal: true

class GoogleContactSyncJob < ApplicationJob
  queue_as :calendar

  def perform
    100.times { break unless GoogleContact.process_next }
    GoogleContactCleanup.process_all
    GoogleContact.wake_pending
  end
end
