# frozen_string_literal: true

module Api
  module Presenters
    # A photo's metadata, linked to its owner and to its full image and thumbnail on the web, which serve WebP to a
    # signed-in browser session. Each photo presenter declares its model and owner link and gives its API and web paths.
    class PhotoPresenter < Base
      def self.photo(model, owner:, exclude: {})
        represents model, exclude: {
          image_id: 'Stored file; fetch the image link.',
          thumbnail_id: 'Stored file; fetch the thumbnail link.'
        }.merge(exclude)
        field :public, 'Whether the photo is public.'
        field :created_at, 'Uploaded.'

        link(:self) { |opts| api_url(opts, api_path) }
        link(owner) { |opts| api_url(opts, owner_path) }
        link(:image) { |opts| image_link(opts) }
        link(:thumbnail) { |opts| image_link(opts, thumbnail: 1) }
      end

      private

      def image_link(opts, **query) = { href: Links.url(opts[:env], web_path, query), type: 'image/webp' }
    end
  end
end
