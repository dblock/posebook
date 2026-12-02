# frozen_string_literal: true

namespace :graphql do
  desc 'Write the GraphQL schema to docs/schema.graphql.'
  task schema: :environment do
    Rails.root.join('docs/schema.graphql').write("#{PosebookSchema.to_definition.strip}\n")
  end
end
