require "test_helper"
require "support/phone_door"
require "puma/server"

# The phone's door (ADR-0035 items 2 to 4, 6, 12 and 13), and its attack table: what a request the phone's listener accepted gets.
class PhoneDoorTest < ActionDispatch::IntegrationTest
  include PhoneDoor

  VERBS = %w[ GET HEAD POST PUT PATCH DELETE OPTIONS ].freeze
  # What may be asked for at the door, by who asks. What a page and a command say of themselves is PhoneReachTest's.
  ANYONE = [ "GET /celular", "POST /celular", "GET /celular/acesso", "GET /parado", "GET /manifest.json" ].freeze
  DEVICE = [ "GET /service-worker.js" ].freeze

  test "with no way on, answers 404 and nothing else to every route and verb, /up included" do
    [ *paths, "/up", "/icon.png", "/assets/x.css", "/nada" ].uniq.each do |path|
      VERBS.each { |verb| assert_nothing door(verb, path), "#{verb} #{path}" }
    end
  end

  test "with a way on, a device of the network that nobody authorised meets the pairing page and what a browser needs for it" do
    open_way
    met = sweep(cookie: nil)

    assert_equal ANYONE.sort, met.reject { |_, status| status.in?([ 303, 404 ]) }.keys.sort
    assert_equal [ "GET /" ], met.select { |_, status| status == 303 }.keys, "a page sends it to the pairing page"
    assert_equal "/celular", door("GET", "/")["location"]
    assert_nothing door("GET", "/assets/#{asset}")
    assert_no_match(/demo|Forno|Início/, door("GET", "/celular").body)
  end

  test "a phone he let in meets what is named for it, and is refused every other route at any verb" do
    open_way
    secret, = authorized
    met = sweep(cookie: secret).reject { |_, status| status.in?([ 403, 404 ]) }.keys

    assert_empty (ANYONE + DEVICE) - met
    assert_empty (met - ANYONE - DEVICE).reject { |route| route.split(" ").then { |verb, path| Phone::Reach.of(verb, path) == :device } }
    assert_equal 200, door("GET", "/assets/#{asset}", cookie: secret).status
    assert_equal "Page not found", door("GET", "/cable", cookie: secret).body, "the socket's own answer to what is no socket"
    %w[ /assets/../secrets /assets/%2e%2e/x.css /assets//x.css /assets/ /celular/ /CELULAR ].each { assert_nothing door("GET", it, cookie: secret), it }
    assert_nothing door("GET", "/", cookie: secret, PATH_INFO: "//celular")
    assert_nothing door("POST", "/celular", cookie: secret, params: { _method: "delete" })
    assert_nothing door("POST", "/", cookie: secret, HTTP_X_HTTP_METHOD_OVERRIDE: "GET")
  end

  test "the computer's port answers as it always did, and has no pairing page" do
    open_way

    get rails_health_check_path
    assert_response :success
    get phone_path
    assert_response :not_found
  end

  test "is a phone's whatever name it writes, and only the way's own address is answered" do
    open_way
    secret, = authorized

    assert_equal 200, door("GET", "/", cookie: secret).status
    [ "localhost:8790", "127.0.0.1", "127.0.0.1:8790", "localhost", "#{HOST}:443", "#{HOST}:#{PORT}", "#{HOST}, localhost", "x.#{HOST}", HOST.upcase, "" ].each do |host|
      assert_nothing door("GET", "/", cookie: secret, host:), host
      assert_nothing door("GET", "/", cookie: secret, host:, HTTP_X_FORWARDED_HOST: HOST, HTTP_X_FORWARDED_PROTO: "https"), host
    end
    assert_nothing door("GET", "/", cookie: secret, REQUEST_URI: "http://localhost:8790/")
  end

  test "no header a proxy or a client adds reaches Rails" do
    open_way
    seen = nil
    app = ->(env) { (seen = env) && [ 200, {}, [] ] }
    env = Rack::MockRequest.env_for("/celular", "HTTP_HOST" => HOST, "HTTP_X_FORWARDED_HOST" => "localhost:8790", "HTTP_X_FORWARDED_FOR" => "aparelho-demo", "HTTP_FORWARDED" => "host=localhost",
      "HTTP_X_REAL_IP" => "aparelho-demo", "HTTP_CLIENT_IP" => "aparelho-demo", "HTTP_X_ORIGINAL_URL" => "/mcp", "HTTP_VENDOR_USER_LOGIN" => "marina-demo", "HTTP_COOKIE" => "_brain_session=x; outro=y")
    Phone::Door.new(env, app).call.last.close

    assert_equal %w[ HTTP_COOKIE HTTP_HOST ], seen.keys.grep(/\AHTTP_/).sort
    assert_equal [ "", "https", "#{ORIGIN}/celular" ], [ seen["HTTP_COOKIE"], seen["rack.url_scheme"], ActionDispatch::Request.new(seen).original_url ]
  end

  test "a token opens nothing from outside, and is not even looked up" do
    open_way
    secret, = authorized
    token = in_person { AccessToken.issue(name: "Codex", scopes: %w[ read write relay ]) }

    [ [ "POST", "/mcp" ], [ "GET", "/tarefas.json" ], [ "GET", "/" ], [ "GET", "/celular" ] ].each do |verb, path|
      assert_nothing door(verb, path, cookie: secret, HTTP_AUTHORIZATION: "Bearer #{token.token}", HTTP_ACCEPT: "application/json"), path
    end
    assert_nil token.reload.last_used_at
  end

  test "neither port reads the other's cookie" do
    open_way
    secret, = authorized
    get dev_session_path
    computer = cookies["_brain_session"]
    assert computer.present?

    answer = door("GET", "/", HTTP_COOKIE: "_brain_session=#{computer}")
    assert_equal [ 303, "/celular" ], [ answer.status, answer["location"] ]

    reset!
    get root_path, headers: { "Cookie" => "#{Phone::Door::COOKIE}=#{secret}" }
    assert_response :unauthorized
  end

  test "a page of the internet that calls the address from his phone's browser gets nothing" do
    open_way
    secret, device = pair

    [ "https://evil.example.com", "http://#{HOST}", "null", "https://#{HOST}:8443", "" ].each do |origin|
      assert_nothing door("POST", "/celular", origin:, params: { code: "x" }), origin
      assert_nothing door("GET", "/celular", origin:, cookie: secret), origin
    end
    assert_nothing door("POST", "/celular", origin: nil, params: { code: "x" }), "a write that says no page"
    assert_equal 0, device.reload.code_tries

    answer = door("GET", "/celular", origin: ORIGIN, cookie: secret)
    assert_empty answer.headers.keys.grep(/access-control/i)
  end

  test "another program of the computer that calls the phone's port has no device's cookie, and stays outside" do
    open_way

    [ nil, "x", "a" * 43, "%00", Device.digest("a") ].each { assert_equal 303, door("GET", "/", cookie: it).status, it.inspect }
  end

  test "a request the way says came from the open internet is refused, a phone's of his too" do
    open_way
    secret, = authorized

    assert_nothing door("GET", "/", cookie: secret, HTTP_X_PRACA_PUBLICA: "?1")
    assert_nothing door("GET", "/celular", HTTP_X_PRACA_PUBLICA: "")
  end

  test "the cookie is the door's own, out of reach of scripts and of every other site" do
    open_way
    answer = door("POST", "/celular", params: { code: in_person { Device.start_pairing }.pairing_code })

    assert_match(/\A__Host-brain_phone=[\w-]{43}; path=\/; max-age=34560000; secure; httponly; samesite=strict\z/, answer["set-cookie"])
    assert_not_includes answer["set-cookie"], Device.waiting.session_digest
  end

  test "keeps no copy of any answer, and says neither the release nor the computer's session" do
    open_way
    secret, = authorized

    [ "/", "/celular", "/parado", "/manifest.json", "/icon.png", "/assets/#{asset}", "/service-worker.js" ].each do |path|
      answer = door("GET", path, cookie: secret)
      assert_equal "no-store", answer["cache-control"], path
      assert_empty answer.headers.keys.map(&:downcase) & %w[ etag last-modified x-brain-version set-cookie ], path
    end
  end

  test "Turbo keeps no copy of a page there, and /parado has no address of the computer's to press" do
    open_way
    secret, = authorized
    machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new.tap { |fake| fake.define_singleton_method(:start_address) { "brain-abcdefghijkl" } }

    assert_match %(<meta name="turbo-cache-control" content="no-cache">), door("GET", "/", cookie: secret).body
    get offline_path
    assert_match "brain-abcdefghijkl", response.body
    assert_no_match(/turbo-cache-control/, response.body)
    assert_no_match(/brain-abcdefghijkl/, door("GET", "/parado").then { it.body + it.headers.to_s })
  ensure
    Health::Checks.machine = machine
  end

  test "a phone taken away is out at its next request, and its browser drops what it kept" do
    open_way
    secret, device = authorized
    in_person { device.take_away }

    page, asset_answer = door("GET", "/", cookie: secret), door("GET", "/assets/#{asset}", cookie: secret)
    assert_equal [ 303, 404 ], [ page.status, asset_answer.status ]
    assert_equal [ %("cache", "storage"), nil ], [ asset_answer["clear-site-data"], asset_answer["set-cookie"] ], "the next page is to say why"
    ended, field = door("GET", "/celular/acesso", cookie: secret), door("GET", "/celular", cookie: secret)
    [ page, ended, field ].each { assert_equal %("cache", "storage"), it["clear-site-data"] }
    [ page, ended ].each { |answer| assert_match(/\A__Host-brain_phone=over; path=\/; max-age=2592000; secure; httponly; samesite=strict\z/, answer["set-cookie"]) }
    assert_match(/\A__Host-brain_phone=; path=\/; max-age=0;/, field["set-cookie"])
  end

  test "Voltar after the access ended is told so at each address he was at, until he asks for the field of the code" do
    open_way
    2.times do
      [ "/", "/tarefas/TASK-0901", "/configuracoes/privacidade" ].each do |path|
        answer = door("GET", path, cookie: "over")
        assert_equal [ 303, "/celular/acesso" ], [ answer.status, answer["location"] ], path
        assert_empty answer.body
      end
    end
    assert_equal 404, door("GET", "/tarefas.json", cookie: "over").status

    field = door("GET", "/celular", cookie: "over")
    assert_match "name=\"code\"", field.body
    assert_match(/\A__Host-brain_phone=; path=\/; max-age=0;/, field["set-cookie"])
  end

  test "a phone taken away is told so wherever it was going, by a page that says nothing of his, and a stranger is told nothing" do
    open_way
    secret, device = authorized
    in_person { device.take_away }

    [ %w[ GET / ], %w[ GET /tarefas ], %w[ GET /tarefas/TASK-0901 ], %w[ POST /tarefas ], %w[ GET /configuracoes/privacidade ] ].each do |verb, path|
      answer = door(verb, path, cookie: secret)
      assert_equal [ 303, "/celular/acesso", %("cache", "storage") ], [ answer.status, answer["location"], answer["clear-site-data"] ], path
      assert_nothing door(verb, path) unless path == "/"
    end
    %w[ /tarefas.json /cable /service-worker.js /nada ].each { assert_equal 404, door("GET", it, cookie: secret).status, it }

    page = door("GET", "/celular/acesso")
    assert_equal 200, page.status
    assert_equal I18n.t("phones.ended.title"), Nokogiri::HTML5(page.body).title
    assert_no_match(/demo|Forno|TASK|<script|<link/, page.body)
  end

  test "each page a phone gets with no way in asks for no file, and has the two themes' colours in it" do
    open_way
    [ "/celular", "/celular/acesso", "/parado" ].each do |path|
      page = Nokogiri::HTML5(door("GET", path).body)
      assert_empty page.css("link, script[src], img").map(&:to_html), path
      assert_equal "reload", page.at_css("meta[name='turbo-visit-control']")["content"], path
      style = page.at_css("style").text
      PhonesHelper::COLOURS.each { |name| assert_equal 2, style.scan(/#{name}: [^;]+;/).size, "#{path} #{name}" }
      assert_equal 2, style.scan(/--color-primary: ([^;]+);/).uniq.size, "light and dark"
      assert_equal %w[ light dark ], [ style[/\A\s*:root \{[^}]*color-scheme: (\w+)/, 1], style[/prefers-color-scheme: dark\) \{ :root \{[^}]*color-scheme: (\w+)/, 1] ], path
    end
  end

  test "says at the phone's door that the computer is another one, and names nothing of it" do
    open_way
    secret, = authorized
    machine, Health::Checks.machine = Health::Checks.machine, FakeHealthMachine.new.tap { |fake| fake.define_singleton_method(:start_address) { "brain-abcdefghijkl" } }

    assert_equal I18n.t("pwa.phone_description"), JSON.parse(door("GET", "/manifest.json").body)["description"]
    worker = door("GET", "/service-worker.js", cookie: secret).body
    assert_match %(const CACHE = "brain-offline-#{Brain::Constants::VERSION}"), worker
    assert_no_match(/abcdefghijkl/, worker)
    get pwa_service_worker_path(format: :js)
    assert_match "brain-abcdefghijkl", response.body
    assert_no_match(/AbortSignal/, response.body, "the computer's waits as it always did")
  ensure
    Health::Checks.machine = machine
  end

  test "names on the page of a computer that does not answer the program of an extension that ships with Brain, and no other's" do
    open_way
    generic, named = I18n.t("offline.phone.some_program"), I18n.t("offline.phone.program", program: "Padaria VPN")
    assert_match generic, door("GET", "/parado").body

    Batches::PhoneWay.phone_program = "  Padaria\nVPN "
    assert_match named, door("GET", "/parado").body
    Extension.find_by!(name: "batches").update_columns(kind: "native")
    Phone::Look::Asked.clear
    assert_match generic, door("GET", "/parado").body, "one of his own folder"
  end

  test "thirty days without use end it, and a day before they do not" do
    open_way
    secret, = authorized

    travel 29.days
    answer = door("GET", "/", cookie: secret)
    assert_equal 200, answer.status
    assert_equal secret, secret_in(answer), "the use moves the browser's end too"
    travel 29.days
    assert_equal 200, door("GET", "/", cookie: secret).status
    travel 30.days
    assert_equal 303, door("GET", "/", cookie: secret).status
  end

  test "a form's token is of the phone whose page it came in, and of no other" do
    open_way
    pages = Array.new(2) { authorized }
    before, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
    token = door("GET", "/", cookie: pages.first.first).body[/<meta name="csrf-token" content="([^"]+)"/, 1]

    good = pages.map do |_, device|
      request = ActionDispatch::Request.new(Rack::MockRequest.env_for("/", PhonePortGuard::VISIT => Phone::Door::Visit.new(nil, device)))
      HomeController.new.tap { it.set_request!(request) }.send(:valid_authenticity_token?, nil, token)
    end
    assert_equal [ true, false ], good
  ensure
    ActionController::Base.allow_forgery_protection = before
  end

  test "one stranger is answered at a time, and a phone he let in waits for none" do
    open_way
    secret, = authorized
    assert Phone::Door::STRANGERS.try_acquire

    assert_equal [ 503, "" ], door("GET", "/celular").then { [ it.status, it.body ] }
    assert_equal 200, door("GET", "/", cookie: secret).status
  ensure
    Phone::Door::STRANGERS.release
    2.times { assert_equal 200, door("GET", "/celular").status }
    assert_equal 1, Phone::Door::STRANGERS.available_permits
  end

  test "a stranger's place is free again when the page breaks" do
    open_way
    env = Rack::MockRequest.env_for("/celular", "HTTP_HOST" => HOST)

    assert_raises(ZeroDivisionError) { Phone::Door.new(env, ->(_) { 1 / 0 }).call }
    assert_equal 200, door("GET", "/celular").status
  end

  test "a cookie that is no text gets the same 404" do
    open_way
    [ "%FF", "a%C3", "\xFF" ].each do |value|
      [ "/", "/celular", "/icon.png" ].each { |path| assert_nothing door("GET", path, cookie: value), "#{path} #{value.inspect}" }
    end
    assert_equal 200, door("GET", "/celular", HTTP_COOKIE: "outro=%FF").status
  end

  test "whoever is not in writes no line of the log, and a phone he let in does" do
    open_way
    secret, = authorized
    log = StringIO.new
    broadcast = ActiveSupport::Logger.new(log, level: :info).tap { Rails.logger.broadcast_to(it) }

    3.times { door("GET", "/celular") }
    [ door("GET", "/"), door("GET", "/nada"), door("POST", "/celular", params: { code: "ZZZZZZZZ" }) ]
    assert_empty log.string
    door("GET", "/", cookie: secret)
    assert_match %(Started GET "/"), log.string
  ensure
    Rails.logger.stop_broadcasting_to(broadcast) if broadcast
  end

  # The whole of Rails behind a real Puma with two listeners, and a client that writes its bytes.
  test "through a real Puma, each listener meets its own Brain" do
    open_way
    secret, = authorized
    computer, phone = Array.new(2) { TCPServer.new("127.0.0.1", 0) }
    Brain::PhonePort.number = phone.addr[1]
    Phone::Way.path.write({ extension: "batches", address: ORIGIN, door: phone.addr[1] }.to_json)
    server = Puma::Server.new(Rails.application, nil, min_threads: 1, max_threads: 3, log_writer: Puma::LogWriter.strings)
    server.binder.ios = [ computer, phone ]
    server.run

    host = "localhost:#{computer.addr[1]}"
    assert_match(/\AHTTP\/1.1 200/, wire(computer, "GET /up HTTP/1.1", "Host: #{host}"))
    [ "GET /up HTTP/1.1", "GET http://#{host}/up HTTP/1.1", "GET / HTTP/1.1", "POST /mcp HTTP/1.1" ].each do |line|
      assert_match(/\AHTTP\/1.1 404.*\r\n\r\n\z/m, wire(phone, line, "Host: #{host}", "X-Forwarded-Host: #{HOST}", "Content-Length: 0"), line)
    end
    assert_match(/\AHTTP\/1.1 200/, wire(phone, "GET /celular HTTP/1.1", "Host: #{HOST}"))
    assert_match(/\AHTTP\/1.1 200/, wire(phone, "GET / HTTP/1.1", "Host: #{HOST}", "Cookie: __Host-brain_phone=#{secret}"))
    assert_match(/\AHTTP\/1.1 404/, wire(phone, "GET / HTTP/1.1", "Host: #{HOST}", "Cookie: __Host-brain_phone=#{secret}", "Authorization: Bearer x"))
  ensure
    server&.stop(true)
  end

  private
    # Each route Brain draws, at each verb it takes, by what the door answers it.
    def sweep(cookie:)
      routes.to_h { |verb, path| [ "#{verb} #{path}", door(verb, path, cookie:).status ] }
    end

    def routes
      Rails.application.routes.routes.flat_map do |route|
        path = path_of(route)
        verbs = route.verb.presence&.split("|") || VERBS - %w[ HEAD ]
        verbs.map { [ it, path ] }
      end.uniq + [ [ "GET", "/manifest.json" ], [ "GET", "/service-worker.js" ] ]
    end

    def paths = routes.map(&:last)

    def path_of(route)
      required = route.required_parts.index_with { "1" }
      route.path.spec.to_s.delete_suffix("(.:format)").gsub(/[:*](\w+)/) { required[$1.to_sym] || "1" }.delete("()")
    end

    def asset = Rails.application.assets.load_path.assets.find { it.logical_path.to_s == "application.js" }.digested_path

    def wire(listener, line, *headers)
      socket = TCPSocket.new("127.0.0.1", listener.addr[1])
      socket.write([ line, *headers, "Connection: close", "", "" ].join("\r\n"))
      Timeout.timeout(60) { socket.read }
    ensure
      socket&.close
    end
end
