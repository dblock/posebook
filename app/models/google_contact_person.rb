# frozen_string_literal: true

require 'vips'

# Builds the Google contact fields Posebook owns from a person's account profile. Private coordinator notes and
# per-program display name overrides stay in Posebook.
class GoogleContactPerson
  FIELDS = %i[names nicknames email_addresses phone_numbers genders urls client_data]
           .map { |name| name.to_s.camelize(:lower) }.join(',').freeze

  def initialize(user)
    @user = user
  end

  def build
    people = Google::Apis::PeopleV1
    people::Person.new(
      names: [people::Name.new(unstructured_name: @user.name)],
      nicknames: list(people::Nickname, @user.display_name), email_addresses: list(people::EmailAddress, @user.email),
      phone_numbers: list(people::PhoneNumber, @user.phone), genders: list(people::Gender, @user.gender),
      urls: list(people::Url, instagram_url, type: 'Instagram'),
      client_data: [people::ClientData.new(key: 'posebook', value: @user.id.to_s)]
    )
  end

  def fingerprint
    Digest::SHA256.hexdigest(build.to_json)
  end

  def photo
    @user.primary_profile_photo
  end

  # Google stores contact photos as JPEG or PNG; Posebook keeps square WebP thumbnails.
  def photo_bytes
    Vips::Image.new_from_buffer(photo.bytes(thumbnail: true), '').write_to_buffer('.jpg', Q: 85, strip: true)
  end

  private

  def instagram_url
    InstagramProfile.url(@user.instagram_handle)
  end

  def list(type, value, **attributes)
    value.present? ? [type.new(value: value, **attributes)] : []
  end
end
