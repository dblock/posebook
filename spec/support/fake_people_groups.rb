# frozen_string_literal: true

# Contact groups for the fake People API.
module FakePeopleGroups
  def members(group_name)
    @groups.values.find { |group| group[:name] == group_name }&.fetch(:members).to_a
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

  def memberships(resource)
    @groups.select { |_, group| group[:members].include?(resource) }.keys.map do |name|
      Google::Apis::PeopleV1::Membership.new(
        contact_group_membership: Google::Apis::PeopleV1::ContactGroupMembership.new(contact_group_resource_name: name)
      )
    end
  end
end
