# frozen_string_literal: true

module Api
  # Declares a read-only resource: a show route and, with `page:`, a cursor-paged index, both limited to the records a
  # scope gives the token's user, so records outside it are not found. The scope runs in the endpoint, so it can read
  # route parameters such as a parent ID. Extend an endpoint class with this module.
  module Resources
    def scoped_resource(name, item:, description:, page: nil, order: nil, &scope)
      helpers = Module.new { define_method(:scoped_records) { instance_exec(current_user, &scope) } }
      resource name do
        extend Resources

        helpers helpers
        scoped_index(page:, order:, description:) if page
        scoped_show(item:, description:)
      end
    end

    private

    def scoped_index(page:, order:, description:)
      desc "#{description}.", success: page
      params { optional :cursor, type: String, desc: 'A cursor from a next or prev link.' }
      get { present CursorPage.new(scoped_records.order_by(order), cursor: params[:cursor]), with: page }
    end

    def scoped_show(item:, description:)
      desc "One of the #{description.downcase_first}, by ID#{' or slug' if item.model.include?(Mongoid::Slug)}.",
           success: item
      params { requires :id, type: String, desc: 'ID or slug.' }
      get(':id') { present scoped_records.find(params[:id]), with: item }
    end
  end
end
