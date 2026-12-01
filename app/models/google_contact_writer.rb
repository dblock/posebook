# frozen_string_literal: true

# Applies a contact's desired fields, photo, and labels to Google, saving each step's result as it completes so
# a retry never creates a second contact.
class GoogleContactWriter
  def initialize(contact, connection)
    @contact = contact
    @service = connection.people_service
  end

  def write(roster)
    target = label_ids(roster.labels) | roster.held_label_ids(@contact.label_ids)
    return delete if target.empty?

    person = GoogleContactPerson.new(@contact.user)
    save_person(person) if stale?(person)
    save_photo(person)
    apply_labels(target)
  end

  private

  def stale?(person)
    @contact.verify || @contact.fingerprint != person.fingerprint || !@contact.resource_name
  end

  def label_ids(labels)
    labels.map { |program, kind| GoogleContactLabel.ensure(@service, @contact.google_account_id, program, kind).id }
  end

  def delete
    remove_contact if @contact.resource_name
    store(resource_name: nil, fingerprint: nil, photo_id: nil, label_ids: [])
  end

  def remove_contact
    @service.delete_person_contact(@contact.resource_name)
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404
  end

  def save_person(person)
    current = existing if @contact.resource_name
    return create_person(person) unless current

    keep_present_labels(current) if @contact.verify
    update_person(current, person) unless @contact.fingerprint == person.fingerprint
  end

  def create_person(person)
    created = @service.create_person_contact(person.build, person_fields: 'metadata')
    store(resource_name: created.resource_name, photo_id: nil, label_ids: [], fingerprint: person.fingerprint)
  end

  def update_person(current, person)
    payload = person.build
    payload.etag = current.etag
    @service.update_person_contact(@contact.resource_name, payload, update_person_fields: GoogleContactPerson::FIELDS,
                                                                    person_fields: 'metadata')
    store(fingerprint: person.fingerprint)
  end

  # A contact deleted in Google while the person is still on a connected program is created again.
  def existing
    @service.get_person(@contact.resource_name, person_fields: 'metadata,memberships')
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404

    nil
  end

  # Forgets labels removed from the contact in Google, so they are added back.
  def keep_present_labels(current)
    groups = Array(current.memberships).filter_map { |item| item.contact_group_membership&.contact_group_resource_name }
    store(label_ids: GoogleContactLabel.in(id: @contact.label_ids).in(resource_name: groups).pluck(:id))
  end

  def save_photo(person)
    photo = person.photo
    return if photo&.id == @contact.photo_id

    if photo
      request = Google::Apis::PeopleV1::UpdateContactPhotoRequest.new(photo_bytes: person.photo_bytes)
      @service.update_person_contact_photo(@contact.resource_name, request)
    else
      @service.delete_person_contact_photo(@contact.resource_name)
    end
    store(photo_id: photo&.id)
  end

  def apply_labels(target)
    current = @contact.label_ids
    groups = GoogleContactLabel.in(id: target | current).pluck(:id, :resource_name).to_h
    contact = [@contact.resource_name]
    (target - current).each { |id| modify(groups[id], resource_names_to_add: contact) }
    (current - target).each { |id| modify(groups[id], resource_names_to_remove: contact) }
    store(label_ids: target)
  end

  def modify(group, **changes)
    return unless group

    request = Google::Apis::PeopleV1::ModifyContactGroupMembersRequest.new(**changes)
    @service.modify_contact_group_members(group, request)
  rescue Google::Apis::ClientError => e
    raise unless e.status_code == 404
  end

  def store(**changes)
    @contact.class.collection.find(_id: @contact.id).update_one('$set' => changes)
    @contact.assign_attributes(changes)
  end
end
