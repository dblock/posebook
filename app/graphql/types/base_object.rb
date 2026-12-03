# frozen_string_literal: true

module Types
  # Types that expose a model declare it with `model`, and exclude its unexposed stored fields with a reason;
  # spec/graphql/posebook_schema_spec.rb checks that every other stored field is exposed.
  class BaseObject < GraphQL::Schema::Object
    HISTORY = { version: 'Audit revision.', modifier_id: 'Audit author.' }.freeze

    class << self
      attr_reader :model, :excluded

      def exposes(model, exclude: {})
        @model = model
        @excluded = exclude.merge(HISTORY.select { |name, _| model.fields.key?(name.to_s) })
        field :id, GraphQL::Types::ID, null: false
        %i[created_at updated_at].each do |name|
          field name, GraphQL::Types::ISO8601DateTime, null: false if model.fields.key?(name.to_s)
        end
      end

      # A CursorPage of this type: its records and the cursors of the next and previous pages.
      def page_type
        node = self
        @page_type ||= Class.new(GraphQL::Schema::Object) do
          graphql_name "#{node.graphql_name}Page"
          description "A page of #{node.graphql_name.pluralize}."
          field :nodes, [node], null: false, method: :records
          field :next_cursor, String, 'Pass as `cursor` for the next page, if any.'
          field :previous_cursor, String, 'Pass as `cursor` for the previous page, if any.'
        end
      end

      # A paged field; its resolver returns criteria with one sort field, ending in a compound index with _id.
      def paged(name, type, description, &)
        field(name, type.page_type, description, null: false) do
          argument :cursor, String, 'A cursor from a previous page.', required: false
          instance_eval(&) if block_given?
        end
      end
    end

    def page(criteria, cursor) = CursorPage.new(criteria, cursor:)
  end
end
