# frozen_string_literal: true

module Api
  # Declares a read-only resource: a show route and, with `index:`, a cursor-paged index, both limited to the records a
  # scope gives the token's user, so records outside it are not found. The scope runs in the endpoint, so it can read
  # route parameters such as a parent ID. Extend an endpoint class with this module.
  #
  # An index takes its page presenter and an `order:` hash, or a lambda that runs in the endpoint, takes the scoped
  # records, and filters and sorts them. Its `filters:` parameter block declares query parameters for page links.
  module Resources
    # Declared filter values, without the cursor and route parameters, for page links to repeat.
    module Filters
      def filter_values
        declared(params, include_missing: false).except('cursor', *env[Grape::Env::GRAPE_ROUTING_ARGS].keys.map(&:to_s))
      end
    end

    def scoped_resource(name, item:, description:, index: nil, &scope)
      helpers = record_helpers(index&.fetch(:order), scope)
      resource name do
        extend Resources

        helpers Filters, helpers
        scoped_index(**index.except(:order), description:) if index
        scoped_show(item:, description:)
      end
    end

    private

    def record_helpers(order, scope)
      Module.new do
        define_method(:scoped_records) { instance_exec(current_user, &scope) }
        define_method(:indexed_records) do
          order.respond_to?(:call) ? instance_exec(scoped_records, &order) : scoped_records.order_by(order)
        end
      end
    end

    def scoped_index(page:, description:, filters: nil)
      desc "#{description}.", success: page
      params do
        optional :cursor, type: String, desc: 'A cursor from a next or prev link.'
        instance_exec(&filters) if filters
      end
      get do
        env[Presenters::Page::QUERY] = filter_values
        present CursorPage.new(indexed_records, cursor: params[:cursor]), with: page
      end
    end

    def scoped_show(item:, description:)
      desc "One of the #{description.downcase_first}, by ID#{' or slug' if item.model.include?(Mongoid::Slug)}.",
           success: item
      params { requires :id, type: String, desc: 'ID or slug.' }
      get(':id') { present scoped_records.find(params[:id]), with: item }
    end
  end
end
