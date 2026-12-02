# frozen_string_literal: true

get 'google_calendar/callback', to: 'google_calendar_callbacks#show', as: :google_calendar_callback
resources :programs, only: [] do
  resource :google_sync, controller: 'google_syncs', only: %i[show create update destroy]
end
