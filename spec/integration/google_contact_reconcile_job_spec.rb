# frozen_string_literal: true

require 'rails_helper'

RSpec.describe GoogleContactReconcileJob, :aggregate_failures, :database do
  include_context 'with Google Contacts'

  before do
    connect
    GoogleContact.enqueue_program(program)
    drain
  end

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
end
