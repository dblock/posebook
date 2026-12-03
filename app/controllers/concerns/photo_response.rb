# frozen_string_literal: true

module PhotoResponse
  # Photo files are written once at upload and never change, so viewers' browsers may keep them.
  CACHE_CONTROL = { private: true, max_age: 365.days.to_i, extras: ['immutable'].freeze }.freeze

  private

  def send_photo(photo)
    thumbnail = params[:thumbnail] == '1'
    response.strong_etag = (thumbnail ? photo.thumbnail_id : photo.image_id).to_s
    response.cache_control.replace(CACHE_CONTROL)
    return head :not_modified if request.fresh?(response)

    send_data photo.bytes(thumbnail: thumbnail),
              type: 'image/webp', disposition: 'inline', filename: 'photo.webp'
  end
end
