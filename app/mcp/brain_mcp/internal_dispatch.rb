require "json"
require "rack"

module BrainMcp
  # Dispatches an MCP tool call as an internal Rack request through the Rails
  # router to the same controller action served to HTML and JSON clients (ADR-0002).
  #
  # The params travel where the JSON face takes them (spec/03 §1): a GET's in its query, any other command's in a JSON
  # body. Each dispatch starts and ends with a fresh Current, so nothing one call set (its voice, its quote, the events it
  # recorded) is seen by the next one the same /mcp request makes.
  module InternalDispatch
    # Marks the requests /mcp dispatches, so the command layer records `via: mcp` (D-06). A Rack env key, not a header:
    # an HTTP client can name any header it likes, but nothing it sends lands on a key without the HTTP_ prefix.
    VIA_KEY = "brain.via"

    module_function

    def call(method:, path:, token:, params: nil, host: "127.0.0.1")
      verb = method.to_s.upcase
      query = verb.in?(%w[ GET HEAD ])
      target = query && params.present? ? "#{path}?#{Rack::Utils.build_nested_query(params.compact)}" : path
      body = query ? "" : JSON.generate(params || {})
      env = Rack::MockRequest.env_for(
        target,
        method: verb,
        input: body,
        "CONTENT_TYPE" => "application/json",
        "HTTP_ACCEPT" => "application/json",
        "HTTP_AUTHORIZATION" => "Bearer #{token}",
        "HTTP_HOST" => host,
        VIA_KEY => "mcp"
      )

      # The app's own env (the log's parameter filter among it), which the router alone would not add: without it, the
      # log wrote a dispatched call's params in the clear, a question to Brain or a credential's value included.
      env = Rails.application.env_config.merge(env)

      isolated do
        status, headers, response_body = Rails.application.routes.call(env)
        begin
          { status: status, headers: headers, body: parse(status, collect_body(response_body)) }
        ensure
          response_body.close if response_body.respond_to?(:close)
        end
      end
    end

    def isolated
      previous = Current.instance.attributes.dup
      Current.reset
      yield
    ensure
      Current.reset
      Current.instance.attributes = previous
    end

    # The command layer answers in its envelope; anything else (a route that does not exist) is told in the same shape.
    def parse(status, raw)
      raw.empty? ? {} : JSON.parse(raw)
    rescue JSON::ParserError
      error = status == 404 ? Brain::Error::NotFound.new : Brain::Error::Usage.new
      { "ok" => false, "error" => error.to_h.stringify_keys }
    end

    def collect_body(response_body)
      chunks = []
      response_body.each { |chunk| chunks << chunk }
      chunks.join
    end
  end
end
