# The phone's door (ADR-0035 items 2 to 4, 6, 12 and 13): every request the phone's listener accepted (Brain::PhonePort) comes here
# before Rails reads it. What is not named is refused, and each refusal is the same 404, empty, so none says what was wrong.
class Phone::Door
  # Who came in: the way, the device its cookie is of, and the secret the pairing page gives it, which only the door writes out.
  Visit = Struct.new(:way, :device, :secret)

  # With no `Domain`, over `https` alone and out of reach of scripts: a browser keeps a `__Host-` cookie on no other terms.
  COOKIE = "__Host-brain_phone"
  SECRET = /\A[\w-]{43}\z/
  # The most a browser keeps a cookie. The device's own end comes first (Device::Access::UNUSED_FOR).
  KEPT_FOR = 400.days

  # Where a phone that was in, and is not any more, is told so.
  ENDED = "/celular/acesso"
  # What its cookie says from then on, with nothing secret in it, until he asks for the field of the code: the browser's Voltar goes to the
  # addresses he was at, and a phone with no cookie would find none of them there, with a record's code still written in the bar.
  OVER = "over"
  PAIRING = "/celular"

  # What anyone who reaches the address may ask for: the pairing page, and what a browser asks for with no cookie.
  FOR_ANYONE = { PAIRING => %w[ GET POST ], ENDED => %w[ GET ], "/parado" => %w[ GET ], "/manifest.json" => %w[ GET ], "/icon.png" => %w[ GET ], "/icon.svg" => %w[ GET ] }.freeze
  # What a device of his may ask for that is no page and no command. Those say so themselves (Phone::Reach).
  FOR_A_DEVICE = { "/cable" => %w[ GET ], "/service-worker.js" => %w[ GET ] }.freeze
  ASSET = %r{\A/assets(/[\w-]+)*/[\w-]+(\.[\w-]+)+\z}

  # The headers Rails gets to read. The others go, so one that a proxy adds, or a client writes as if it were one, says nothing.
  HEADERS = %w[ HTTP_VERSION HTTP_HOST HTTP_ORIGIN HTTP_REFERER HTTP_COOKIE HTTP_USER_AGENT HTTP_ACCEPT HTTP_ACCEPT_LANGUAGE HTTP_CONNECTION HTTP_UPGRADE
    HTTP_SEC_WEBSOCKET_KEY HTTP_SEC_WEBSOCKET_VERSION HTTP_SEC_WEBSOCKET_PROTOCOL HTTP_SEC_WEBSOCKET_EXTENSIONS HTTP_SEC_FETCH_SITE HTTP_SEC_FETCH_MODE
    HTTP_SEC_FETCH_DEST HTTP_X_CSRF_TOKEN HTTP_X_REQUESTED_WITH HTTP_TURBO_FRAME HTTP_X_TURBO_REQUEST_ID HTTP_X_SEC_PURPOSE ].freeze

  # An answer's headers that stay inside: which release this is, what a cache would keep a copy by, and the computer's cookies.
  INSIDE = %w[ x-brain-version etag last-modified cache-control set-cookie ].freeze
  # The browser drops what it kept of Brain. Never "cookies", which would take those of every name under the same domain, another
  # of his computers' among them.
  FORGET = { "clear-site-data" => %("cache", "storage") }.freeze

  # Before a device is known, one request at a time, so whoever reaches the address holds one of Puma's threads at most.
  STRANGERS = Concurrent::Semaphore.new(1)

  # Who may ask for this path with this verb: anyone, a device of his, or only he at the computer (`:computer`); nil when Brain has no
  # such address. A phone's page asks it too, of what it would draw (PhoneControlsHelper).
  def self.open_to(verb, path)
    if FOR_ANYONE.fetch(path, []).include?(verb) then :anyone
    elsif FOR_A_DEVICE.fetch(path, []).include?(verb) || (verb == "GET" && ASSET.match?(path)) then :device
    else Phone::Reach.of(verb, path)
    end
  end

  def initialize(env, app)
    @env, @app = env, app
  end

  def call
    refusal = Rails.application.executor.wrap { judge }
    return refusal if refusal
    return answered(503, "refresh" => "2") unless known? || (@alone = STRANGERS.try_acquire)

    pass
  end

  private
    attr_reader :env

    def judge
      @way = Phone::Way.open
      return answered(404) unless @way && addressed?

      come_from_the_way
      allowed = named or return answered(404)
      @cookie = cookie_sent or return answered(404)
      env["HTTP_COOKIE"] = ""
      @device = Device.by_secret(@cookie) if SECRET.match?(@cookie)
      @renewed = @device.note_use if known?
      return turned_away if allowed != :anyone && !known?

      refer_to_the_computer if allowed == :computer
    end

    # The request is for this one address, by his browser: the address and the page that asks are the way's exactly, a write says
    # which page asks, and nobody comes with a token or by a road the way refuses.
    def addressed?
      !env["REQUEST_URI"].to_s.match?(%r{\A[^/]}) && env["HTTP_HOST"] == @way.authority &&
        !env.key?("HTTP_AUTHORIZATION") && @way.refuses&.none? { env.key?(it) } &&
        (env.key?("HTTP_ORIGIN") ? env["HTTP_ORIGIN"] == @way.origin : env["REQUEST_METHOD"].in?(%w[ GET HEAD ]))
    end

    def come_from_the_way
      env.delete_if { |name, _| name.start_with?("HTTP_") && HEADERS.exclude?(name) }
      env.merge!("rack.url_scheme" => "https", "HTTPS" => "on", "SERVER_NAME" => @way.host, "SERVER_PORT" => @way.port.to_s)
    end

    # Who may ask for it, by the verb a form's `_method` makes it.
    def named
      verb = env["REQUEST_METHOD"]
      verb = Rack::MethodOverride.new(nil).method_override(env).presence || verb if verb == "POST"
      verb = "GET" if verb == "HEAD"
      self.class.open_to(verb, env["PATH_INFO"])
    end

    # The request never gets to what it asked for: Rails answers "Faça no computador" in its place, with nothing of what it brought.
    def refer_to_the_computer
      json = env["PATH_INFO"].end_with?(".json")
      env.delete_if { |name, _| name.start_with?("rack.request.", "rack.methodoverride", "action_dispatch.request.") || name.in?(%w[ CONTENT_TYPE CONTENT_LENGTH ORIGINAL_FULLPATH ]) }
      env.merge!("REQUEST_METHOD" => "GET", "PATH_INFO" => json ? "/celular/recusa.json" : "/celular/recusa", "QUERY_STRING" => "", "rack.input" => StringIO.new("".b))
      env["REQUEST_URI"] = env["PATH_INFO"] if env.key?("REQUEST_URI")
      nil
    end

    # What the door's cookie says, empty when there is none, or nil when what came is no text.
    def cookie_sent
      sent = env["HTTP_COOKIE"].to_s.dup.force_encoding(Encoding::UTF_8)
      value = Rack::Utils.parse_cookies_header(sent)[COOKIE].to_s if sent.valid_encoding?
      value if value&.valid_encoding?
    end

    def known? = @device&.let_in?

    # A cookie of no phone that is in, nor of the one that waits: taken away, unused for too long, or never Brain's.
    def dead? = @cookie.present? && !known? && !(@device&.offered? && @device.code_ends_at.future?)

    # A phone that was in is told, wherever it was going, that it is no longer. A stranger's first page is the pairing page. What a page asks
    # for by itself, and all else to a stranger, is not there. That leaves the dead cookie where it is, or the page he opens next would be a
    # stranger's, with nothing on it.
    def turned_away
      if dead? && asked_by_a_page? then answered(404, **FORGET)
      elsif dead? then answered(303, "location" => ENDED, **leaving)
      elsif env["PATH_INFO"] == "/" then answered(303, "location" => PAIRING)
      else answered(404)
      end
    end

    def asked_by_a_page?
      path = env["PATH_INFO"]
      FOR_A_DEVICE.key?(path) || ASSET.match?(path) || path.end_with?(".json")
    end

    def pass
      visit = env[PhonePortGuard::VISIT] = Visit.new(@way, @device)
      status, headers, body = @alone ? unwritten { @app.call(env) } : @app.call(env)
      [ status, sealed(headers).merge(handed(visit)), @alone ? Rack::BodyProxy.new(body) { STRANGERS.release } : body ]
    rescue Exception
      STRANGERS.release if @alone
      raise
    end

    # Whoever reaches the address writes no line of the log, where each would take its place on the disk: errors alone do.
    def unwritten(&) = Rails.logger.silence(Logger::ERROR, &)

    def sealed(headers)
      headers.reject { |name, _| INSIDE.include?(name.downcase) }.merge("cache-control" => "no-store")
    end

    # The cookie the pairing gave, the same one again while the phone is used, or the one that says it is over.
    def handed(visit)
      if visit.secret then cookie(visit.secret, KEPT_FOR)
      elsif @renewed then cookie(@cookie, KEPT_FOR)
      else leaving
      end
    end

    def leaving
      return {} unless dead?

      { **FORGET, **(env["PATH_INFO"] == PAIRING ? cookie("", 0.seconds) : cookie(OVER, Device::Access::UNUSED_FOR)) }
    end

    def cookie(value, lasts)
      { "set-cookie" => "#{COOKIE}=#{value}; path=/; max-age=#{lasts.to_i}; secure; httponly; samesite=strict" }
    end

    def answered(status, **headers)
      [ status, { "content-type" => "text/plain", "cache-control" => "no-store", **headers }, [] ]
    end
end
