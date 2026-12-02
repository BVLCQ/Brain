require "json"
require "rack"

module BrainMcp
  # Dispatches an MCP tool call as an internal Rack request through the Rails
  # router to the same controller action served to HTML and JSON clients (ADR-0002).
  module InternalDispatch
    module_function

    def call(method:, path:, token:, params: nil, host: "127.0.0.1")
      body = params ? JSON.generate(params) : ""
      env = Rack::MockRequest.env_for(
        path,
        method: method.to_s.upcase,
        input: body,
        "CONTENT_TYPE" => "application/json",
        "HTTP_ACCEPT" => "application/json",
        "HTTP_AUTHORIZATION" => "Bearer #{token}",
        "HTTP_HOST" => host,
        "HTTP_X_BRAIN_VIA" => "mcp"
      )

      status, headers, response_body = Rails.application.routes.call(env)
      raw = collect_body(response_body)
      parsed = raw.empty? ? {} : JSON.parse(raw)

      { status: status, headers: headers, body: parsed }
    ensure
      response_body.close if response_body.respond_to?(:close)
    end

    def collect_body(response_body)
      chunks = []
      response_body.each { |chunk| chunks << chunk }
      chunks.join
    end
  end
end
