# frozen_string_literal: true

# An in-memory stand-in for one Google account's People API, so contact sync never reaches real contacts.
class FakePeopleService
  Contact = Struct.new(:person, :etag, :photo, keyword_init: true)

  attr_reader :contacts, :groups, :calls

  def initialize
    @contacts = {}
    @groups = {}
    @calls = []
    @failures = {}
    @sequence = 0
  end

  def fail_next(method, status_code)
    @failures[method] = status_code
  end

  def members(group_name)
    @groups.values.find { |group| group[:name] == group_name }&.fetch(:members).to_a
  end

  def contact_named(name)
    @contacts.values.find { |contact| contact.person.names.first.unstructured_name == name }
  end

  def create_person_contact(person, **)
    record(:create_person_contact)
    resource = "people/c#{next_id}"
    person.resource_name = resource
    @contacts[resource] = Contact.new(person: person, etag: "etag#{next_id}")
    Google::Apis::PeopleV1::Person.new(resource_name: resource, etag: @contacts[resource].etag)
  end

  def get_person(resource, **)
    record(:get_person)
    contact = fetch(@contacts, resource)
    Google::Apis::PeopleV1::Person.new(resource_name: resource, etag: contact.etag)
  end

  def update_person_contact(resource, person, update_person_fields:, **)
    record(:update_person_contact)
    contact = fetch(@contacts, resource)
    raise Google::Apis::ClientError.new('synthetic stale etag', status_code: 400) unless person.etag == contact.etag

    update_person_fields.split(',').each do |field|
      name = field.underscore
      contact.person.public_send(:"#{name}=", person.public_send(name))
    end
    contact.etag = "etag#{next_id}"
    Google::Apis::PeopleV1::Person.new(resource_name: resource, etag: contact.etag)
  end

  def delete_person_contact(resource, **)
    record(:delete_person_contact)
    fetch(@contacts, resource)
    @contacts.delete(resource)
    @groups.each_value { |group| group[:members].delete(resource) }
    nil
  end

  def update_person_contact_photo(resource, request, **)
    record(:update_person_contact_photo)
    fetch(@contacts, resource).photo = request.photo_bytes
    nil
  end

  def delete_person_contact_photo(resource, **)
    record(:delete_person_contact_photo)
    fetch(@contacts, resource).photo = nil
    nil
  end

  def create_contact_group(request, **)
    record(:create_contact_group)
    resource = "contactGroups/g#{next_id}"
    @groups[resource] = { name: request.contact_group.name, etag: "etag#{next_id}", members: Set.new }
    Google::Apis::PeopleV1::ContactGroup.new(resource_name: resource, name: request.contact_group.name)
  end

  def get_contact_group(resource, **)
    record(:get_contact_group)
    group = fetch(@groups, resource)
    Google::Apis::PeopleV1::ContactGroup.new(resource_name: resource, name: group[:name], etag: group[:etag])
  end

  def update_contact_group(resource, request, **)
    record(:update_contact_group)
    fetch(@groups, resource)[:name] = request.contact_group.name
    request.contact_group
  end

  def delete_contact_group(resource, **)
    record(:delete_contact_group)
    fetch(@groups, resource)
    @groups.delete(resource)
    nil
  end

  def modify_contact_group_members(resource, request, **)
    record(:modify_contact_group_members)
    members = fetch(@groups, resource)[:members]
    Array(request.resource_names_to_add).each { |name| members << name if @contacts.key?(name) }
    Array(request.resource_names_to_remove).each { |name| members.delete(name) }
    Google::Apis::PeopleV1::ModifyContactGroupMembersResponse.new
  end

  private

  def record(method)
    @calls << method
    status = @failures.delete(method)
    raise Google::Apis::ClientError.new("synthetic #{status}", status_code: status) if status && status < 500
    raise Google::Apis::ServerError.new("synthetic #{status}", status_code: status) if status
  end

  def fetch(records, resource)
    records.fetch(resource) { raise Google::Apis::ClientError.new('synthetic missing resource', status_code: 404) }
  end

  def next_id
    @sequence += 1
  end
end
