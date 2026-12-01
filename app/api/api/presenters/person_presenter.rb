# frozen_string_literal: true

module Api
  module Presenters
    # A participant in a program the token's user manages, with the contact details coordinators see on the web.
    class PersonPresenter < Base
      represents User

      field :name, 'Account name.'
      field :display_name, 'Public name.'
      field :email, 'Email address.'
      field :phone, 'Phone number in E.164 format, if provided.'
      field :gender, 'Gender, if provided.'
      field :active, 'Whether the account is active.'
      field :instagram_handle, 'Instagram handle, only when the person allows tagging and the account is active.',
            from: :public_instagram_handle
      field :instagram_tagging_allowed, 'Whether the person may be tagged on Instagram.'
      field :primary_profile_photo_id, 'Primary profile photo ID, if any.'
      field :created_at, 'Created.'
      field :updated_at, 'Last updated.'

      link(:self) { |opts| api_url(opts, "/people/#{represented.id}") }
      link(:photos) { |opts| api_url(opts, "/people/#{represented.id}/photos") }
      link(:alternate) { |opts| web_link(opts, "/participants/#{represented.id}") }
    end
  end
end
