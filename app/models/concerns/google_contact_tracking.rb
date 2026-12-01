# frozen_string_literal: true

# Queues Google Contacts updates when profile fields that contacts copy change.
module GoogleContactTracking
  extend ActiveSupport::Concern

  included do
    after_save { GoogleContactQueue.user(id) if previous_changes.keys.intersect?(GoogleContactQueue::PROFILE_FIELDS) }
  end
end
