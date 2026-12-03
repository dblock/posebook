# frozen_string_literal: true

namespace :graphql do
  desc 'Write the GraphQL schema to docs/schema.graphql and the agent plugin.'
  task schema: :environment do
    %w[docs/schema.graphql plugins/posebook/schema.graphql].each do |path|
      Rails.root.join(path).write("#{PosebookSchema.to_definition.strip}\n")
    end
  end
end
