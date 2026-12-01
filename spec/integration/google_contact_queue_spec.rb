# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleContactQueue, :aggregate_failures, :database do
  include_context 'with Google Contacts'

  before { sync_program }

  def coordinators_label = google.members("Posebook: #{program.reload.name} Coordinators")

  it 'adds a model who accepts an invitation' do
    invitation = create_participant_invitation(program, organizer)
    user = InvitationAcceptance.new(token: invitation.token, attributes: user_attributes(name: 'Invited Model')).call
    track_record(user)
    track_participant_membership(program, user)
    drain
    expect(google.contact_named('Invited Model')).to be_present
    expect(google.members("Posebook: #{program.name}")).to include(contact(user).resource_name)
  end

  it 'updates profile changes, deletes deactivated people, and restores them when reactivated' do
    participant.update!(phone: '+12025550199', display_name: 'Ave')
    drain
    expect(person(participant)).to have_attributes(phone_numbers: [have_attributes(value: '+12025550199')],
                                                   nicknames: [have_attributes(value: 'Ave')])
    participant.deactivate
    drain
    expect(contact(participant).resource_name).to be_nil
    expect(google.contact_named('Avery Model')).to be_nil
    participant.reactivate
    drain
    expect(google.contact_named('Avery Model')).to be_present
  end

  it 'uploads photos as JPEG when they are added and removes them when hidden or removed' do
    photo = add_photo(participant)
    drain
    expect(contact(participant).photo_id).to eq(photo.id)
    expect(google.contacts.fetch(contact(participant).resource_name).photo.b).to start_with("\xFF\xD8".b)
    photo.change_visibility(participant.reload, false)
    drain
    expect(contact(participant).photo_id).to be_nil
    photo.change_visibility(participant.reload, true)
    drain
    expect(contact(participant).photo_id).to eq(photo.id)
    photo.remove(participant.reload)
    drain
    expect(contact(participant).photo_id).to be_nil
    expect(google.contacts.fetch(contact(participant).resource_name).photo).to be_nil
  end

  it 'follows program and venue coordinator roles' do
    membership = grant_coordinator_access(program, participant)
    drain
    expect(coordinators_label).to include(contact(participant).resource_name)
    membership.revoke_coordinator_access
    drain
    expect(coordinators_label).not_to include(contact(participant).resource_name)
    venue_coordinator = create_user(name: 'Venue Coordinator')
    venue_membership = grant_venue_access(program.venue, venue_coordinator)
    drain
    expect(coordinators_label).to include(contact(venue_coordinator).resource_name)
    venue_membership.revoke_coordinator_access
    drain
    expect(google.contact_named('Venue Coordinator')).to be_nil
  end

  it 'renames labels with the program' do
    program.update!(name: 'Renamed Drawing')
    drain
    expect(google.groups.values.pluck(:name)).to eq(['Posebook: Renamed Drawing'])
  end

  it 'waits while the connecting organizer lacks access and resumes when it returns' do
    membership = ProgramMembership.find_by(program_id: program.id, user_id: organizer.id)
    membership.revoke_coordinator_access
    participant.update!(phone: '+12025550177')
    calls = google.calls.size
    drain
    expect(contact(participant)).to have_attributes(last_error: 'organizer access required', attempts: 1,
                                                    due_at: be_present)
    expect(google.calls.size).to eq(calls)
    expect(person(participant).phone_numbers.first.value).to eq('+12025550123')
    grant_coordinator_access(program, organizer)
    drain
    expect(contact(participant).reload).to have_attributes(due_at: nil, last_error: nil)
    expect(person(participant).phone_numbers.first.value).to eq('+12025550177')
  end

  it 'queues nothing when the change rolls back' do
    User.with_session do |session|
      session.with_transaction do
        participant.update!(phone: '+12025550166')
        raise Mongo::Error::InvalidTransactionOperation, 'synthetic rollback'
      end
    end
  rescue Mongo::Error::InvalidTransactionOperation
    expect(GoogleContact.where(google_account_id: account, :due_at.ne => nil).count).to eq(0)
  end
end
