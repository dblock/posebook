# frozen_string_literal: true

# The read-only GraphQL API served at POST /graphql. Every record is resolved through the same authorization scopes as
# the web pages, so records the token's user cannot see are null.
class PosebookSchema < GraphQL::Schema
  query Types::QueryType
  max_depth 10
  rescue_from(Mongoid::Errors::DocumentNotFound, Mongoid::Errors::InvalidFind) { nil }
end
