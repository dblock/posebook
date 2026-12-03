# frozen_string_literal: true

require 'rails_helper'

RSpec.describe PosebookSchema, :aggregate_failures do
  types = described_class.types.values.select { it.respond_to?(:model) && it.model }

  %w[docs/schema.graphql plugins/posebook/schema.graphql].each do |path|
    it "matches #{path}; run `bundle exec rake graphql:schema` after changing it" do
      expect(Rails.root.join(path).read).to eq("#{described_class.to_definition.strip}\n")
    end
  end

  types.each do |type|
    it "exposes or excludes every stored #{type.model} field" do
      exposed = type.fields.values.map { it.original_name.to_s }
      missing = type.model.fields.keys.reject do |name|
        name == '_id' || exposed.include?(name) || exposed.include?(name.delete_suffix('_id'))
      end
      expect(missing - type.excluded.keys.map(&:to_s)).to eq([])
      expect(type.excluded.keys.map(&:to_s) - type.model.fields.keys).to eq([])
    end
  end
end
