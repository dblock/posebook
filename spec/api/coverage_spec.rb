# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Api::Coverage, :aggregate_failures do
  let(:presented) { described_class.presenters.group_by(&:model) }

  it 'serves every stored model or lists it as internal or pending' do
    models = described_class.models
    listed = described_class::INTERNAL.keys + described_class::PENDING
    missing = (models - listed - presented.keys).map(&:name)
    expect(missing).to be_empty, "Add these models to the API or to Api::Coverage: #{missing.sort.join(', ')}."
    expect(described_class::PENDING & presented.keys).to be_empty
    expect(described_class::INTERNAL.keys & presented.keys).to be_empty
    expect(described_class::INTERNAL.keys & described_class::PENDING).to be_empty
    expect(listed - models).to be_empty
    expect(described_class::INTERNAL.values).to all(end_with('.'))
  end

  it 'exposes or excludes every stored field of every served model' do
    presented.each do |model, presenters|
      covered = presenters.flat_map { it.exposed_fields + it.exclusions.keys }
      missing = model.fields.keys - covered
      expect(missing).to be_empty, "Expose or exclude #{model} fields in its presenter: #{missing.sort.join(', ')}."
      presenters.each do |presenter|
        expect(presenter.exposed_fields & presenter.exclusions.keys).to be_empty
        expect(presenter.exclusions.values).to all(end_with('.'))
      end
    end
  end
end
