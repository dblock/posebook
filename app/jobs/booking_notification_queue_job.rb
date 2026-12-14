# frozen_string_literal: true

class BookingNotificationQueueJob < ApplicationJob
  queue_as :maintenance

  def perform
    BookingNotificationMaintenance.queue_pending
  end
end
