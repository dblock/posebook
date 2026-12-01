# frozen_string_literal: true

module Api
  module Endpoints
    # Photo metadata for programs, venues, and people, with the same visibility as the web galleries.
    class PhotosEndpoint < Grape::API
      namespace 'programs/:program_id' do
        extend Resources

        params { requires :program_id, type: String, desc: 'Program ID or slug.' }
        scoped_resource :photos, item: Presenters::ProgramPhotoPresenter,
                                 index: { page: Presenters::ProgramPhotosPresenter, order: { created_at: :asc } },
                                 description: 'Photos of a program you manage, oldest first' do |user|
          Program.managed_by(user).find(params[:program_id]).photos
        end
      end

      namespace 'venues/:venue_id' do
        extend Resources

        params { requires :venue_id, type: String, desc: 'Venue ID or slug.' }
        scoped_resource :photos, item: Presenters::VenuePhotoPresenter,
                                 index: { page: Presenters::VenuePhotosPresenter, order: { created_at: :asc } },
                                 description: 'Photos of a venue, only public ones unless you coordinate it, ' \
                                              'oldest first' do |user|
          venue = VenuesEndpoint.records(user).find(params[:venue_id])
          venue.coordinated_by?(user) ? venue.photos : venue.photos.visible
        end
      end

      # Profile photos are embedded in the person, so they come on one page.
      namespace 'people/:person_id' do
        params { requires :person_id, type: String, desc: 'Person ID.' }
        resource :photos do
          helpers do
            def gallery
              person = PeopleEndpoint.records(current_user, params[:person_id]).find(params[:person_id])
              PhotoGallery.new(person, current_user).photos
            end
          end

          desc "A person's profile photos, all of them if you manage a program they participate in, " \
               'public ones otherwise.', success: Presenters::ProfilePhotosPresenter
          get { present Presenters::Page::Whole.new(gallery), with: Presenters::ProfilePhotosPresenter }

          desc "One of a person's profile photos, by ID.", success: Presenters::ProfilePhotoPresenter
          params { requires :id, type: String, desc: 'ID.' }
          get ':id' do
            photo = gallery.find { it.id.to_s == params[:id] }
            raise Mongoid::Errors::DocumentNotFound.new(ProfilePhoto, params[:id]) unless photo

            present photo, with: Presenters::ProfilePhotoPresenter
          end
        end
      end
    end
  end
end
