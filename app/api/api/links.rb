# frozen_string_literal: true

module Api
  # Builds absolute URLs for HAL links from the request, so links work behind any host and mount path.
  module Links
    module_function

    def api(env, path, **query)
      url(env, "#{env['SCRIPT_NAME']}#{path}", query)
    end

    def web(env, path)
      url(env, path, {})
    end

    def url(env, path, query)
      request = Rack::Request.new(env)
      query = query.compact
      "#{request.base_url}#{path}#{"?#{query.to_query}" if query.any?}"
    end
  end
end
