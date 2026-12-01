# frozen_string_literal: true

# A Google contact label Posebook created in one Google account: one per program, plus one for its coordinators.
class GoogleContactLabel
  include Mongoid::Document
  include Mongoid::Timestamps

  KINDS = %w[program coordinators].freeze

  belongs_to :program, inverse_of: nil
  field :google_account_id, type: String
  field :kind, type: String
  field :resource_name, type: String
  field :name, type: String
  index({ google_account_id: 1, program_id: 1, kind: 1 }, unique: true)
  index({ program_id: 1 })
  validates :kind, inclusion: { in: KINDS }

  def self.ensure(service, google_account_id, program, kind)
    collection.find(google_account_id: google_account_id, program_id: program.id, kind: kind).update_one(
      { '$setOnInsert' => { _id: BSON::ObjectId.new, created_at: Time.current, updated_at: Time.current } },
      upsert: true
    )
    find_by(google_account_id: google_account_id, program_id: program.id, kind: kind).tap do |label|
      label.publish(service, program)
    end
  end

  def self.title(program, kind)
    kind == 'coordinators' ? "Posebook: #{program.name} Coordinators" : "Posebook: #{program.name}"
  end

  # Creates the label in Google, recreates it if it was deleted there, and follows program renames.
  def publish(service, program)
    title = self.class.title(program, kind)
    return create_group(service, title) unless resource_name

    rename(service, title) unless name == title
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404

    create_group(service, title)
  end

  # A label deleted in Google is created again on the next contact update, and its contacts are added back.
  def verify(service)
    return unless resource_name

    service.get_contact_group(resource_name)
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404

    GoogleContact.where(label_ids: id).pull(label_ids: id)
    set(resource_name: nil)
  end

  def remove(service)
    service.delete_contact_group(resource_name) if resource_name
    delete
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404

    delete
  end

  private

  def rename(service, title)
    group = service.get_contact_group(resource_name)
    group.name = title
    service.update_contact_group(resource_name,
                                 Google::Apis::PeopleV1::UpdateContactGroupRequest.new(contact_group: group))
    set(name: title)
  end

  def create_group(service, title)
    group = Google::Apis::PeopleV1::ContactGroup.new(name: title)
    created = service.create_contact_group(Google::Apis::PeopleV1::CreateContactGroupRequest.new(contact_group: group))
    claimed = collection.find(_id: id, resource_name: resource_name)
                        .update_one('$set' => { resource_name: created.resource_name, name: title })
    if claimed.modified_count.zero?
      # Another worker created the label first; keep its group and remove the duplicate.
      service.delete_contact_group(created.resource_name)
      return reload
    end

    assign_attributes(resource_name: created.resource_name, name: title)
  end
end
