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

    # Carries the caller of a command into the commands its call runs (the facts of `inbox.artifact_write`): who the
    # outer request already authenticated, so each inner one speaks with that presence, scopes, name and transport, and no
    # credential is passed again. A Rack env key for the same reason as VIA_KEY: it has no HTTP_ prefix, so no header an
    # HTTP client sends can land on it, and only Brain's own code sets it. CSRF: the outer request met the check its own
    # face makes (a verified token, or the owner's session and its authenticity token); the inner one is routed with no
    # cookie and no session store (`routes.call` runs no session middleware), so there is no session for a forged form to
    # ride on, and Commandable skips the check for it outright (`skip_forgery_protection if: :nested_command?`).
    CALLER_KEY = "brain.caller"

    # What of Current a command's caller hands to the commands its call runs. The quote travels in each body, as a
    # relay's always does, so the inner command judges it as the JSON face would.
    CALLER = %i[ presence scopes actor_name actor_kind via zone run device ].freeze

    module_function

    def call(method:, path:, token:, params: nil, host: "127.0.0.1")
      env = env_for(method, path, params, host, "HTTP_AUTHORIZATION" => "Bearer #{token}", VIA_KEY => "mcp")

      isolated { dispatch(env) }
    end

    # Runs a command inside the request at hand, as its caller: the presence, scopes and transport Current holds now.
    def nested(method:, path:, params: nil, host: "127.0.0.1")
      env = env_for(method, path, params, host, CALLER_KEY => Current.attributes.slice(*CALLER).freeze)

      isolated { dispatch(env) }
    end

    def env_for(method, path, params, host, extra)
      verb = method.to_s.upcase
      query = verb.in?(%w[ GET HEAD ])
      target = query && params.present? ? "#{path}?#{Rack::Utils.build_nested_query(params.compact)}" : path
      body = query ? "" : JSON.generate(params || {})

      env = Rack::MockRequest.env_for(target, method: verb, input: body,
        "CONTENT_TYPE" => "application/json", "HTTP_ACCEPT" => "application/json", "HTTP_HOST" => host, **extra)
      # What Rails.application#call adds before the router: the parameter filter above all, so a secret param (M-05)
      # stays out of the log of the request a tool call makes, as it does for the JSON face's.
      env.merge!(Rails.application.env_config)
    end

    def dispatch(env)
      status, headers, response_body = Rails.application.routes.call(env)
      begin
        { status: status, headers: headers, body: parse(status, collect_body(response_body)) }
      ensure
        response_body.close if response_body.respond_to?(:close)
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
