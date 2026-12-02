# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleContactReconcileJob, :aggregate_failures, :database do
  include_context 'with Google Contacts'

  before { sync_program }

  def label = google.groups.find { |_, group| group[:name] == "Posebook: #{program.name}" }

  def reconcile
    described_class.perform_now
    drain
  end

  it 'leaves contacts that are unchanged in Google alone' do
    google.calls.clear
    reconcile
    expect(google.calls).not_to include(:update_person_contact, :create_person_contact, :modify_contact_group_members)
    expect(contact(participant).verify).to be(false)
  end

  it 'recreates a contact deleted in Google' do
    google.contacts.delete(contact(participant).resource_name)
    reconcile
    expect(google.contact_named('Avery Model')).to be_present
    expect(label.last[:members]).to include(contact(participant).resource_name)
  end

  it 'recreates a label deleted in Google with its contacts' do
    google.groups.delete(label.first)
    reconcile
    expect(label.last[:members]).to contain_exactly(contact(participant).resource_name)
  end

  it 'adds a contact back to a label it was removed from in Google' do
    label.last[:members].clear
    reconcile
    expect(label.last[:members]).to contain_exactly(contact(participant).resource_name)
  end

  it 'records and reports a failed label check' do
    allow(NewRelic::Agent).to receive(:notice_error)
    google.fail_next(:get_contact_group, 503)
    reconcile
    expect(SystemEvent.errors.where(kind: 'google_contact_check_failed', program_id: program.id).pluck(:message))
      .to eq(["#{Google::Apis::ServerError}: synthetic 503"])
    expect(NewRelic::Agent).to have_received(:notice_error).with(an_instance_of(Google::Apis::ServerError)).once
  end
end
