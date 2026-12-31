require "test_helper"

# Live updates (E-13, P2-14): every page of the owner listens to his stream and refreshes by morphing, which covers what
# P2-05 … P2-11 and P2-13 left to this task (Início, Tarefas, Revisão, Planejamento, Portfólio, Documentos, Pessoas,
# Decisões, Conquistas, Linha do tempo, Configurações and the activity drawer). Nothing outside his session carries the
# stream's signed name.
class LiveUpdatesTest < ActionDispatch::IntegrationTest
  STREAM = Turbo::StreamsChannel.signed_stream_name(Event::Broadcastable::STREAM)
  UPGRADE = { "Connection" => "Upgrade", "Upgrade" => "websocket", "Sec-WebSocket-Version" => "13",
    "Sec-WebSocket-Key" => SecureRandom.base64(16) }.freeze

  test "every page of the owner listens to his stream and refreshes by morphing, keeping the scroll" do
    turn_on_portfolio
    get dev_session_path

    owner_pages.each do |path|
      get path

      assert_response :success, path
      assert_select "turbo-cable-stream-source[channel='OwnerPagesChannel'][signed-stream-name=?]", STREAM, { count: 1 }, path
      assert_select "meta[name='turbo-refresh-method'][content='morph']", { count: 1 }, path
      assert_select "meta[name='turbo-refresh-scroll'][content='preserve']", { count: 1 }, path
      assert_select "#activity[data-live-keep] turbo-frame#activity_entries", { count: RoutePages.shell?(path) ? 1 : 0 }, path
    end
  end

  # A page is behind only when something was committed after it was asked for: one behind itself would be drawn again for ever.
  test "every page of the owner says the last event it was drawn with, and is not behind as it opens" do
    turn_on_portfolio
    get dev_session_path

    owner_pages.each do |path|
      get path

      assert_select "body[data-controller~=live][data-live-seen-value=?]", Event.last_heard, { count: 1 }, path
    end
  end

  # The morph pairs a row with its fresh render by id, so the item j/k selected stays on its record, not its position,
  # when a row arrives above it. Ids are unique on the page, or the pairing would be wrong.
  test "every row the keys walk carries its record's id, once on its page" do
    turn_on_portfolio
    get dev_session_path
    rows = 0

    owner_pages.each do |path|
      get path

      ids = css_select("[data-navigable-list-target=item]").reject { it.ancestors("[data-live-keep]").any? }.map { it["id"] }
      assert ids.all?(&:present?), "a navigable row without an id on #{path}"
      all_ids = css_select("[id]").map { it["id"] }
      assert_equal all_ids.uniq.size, all_ids.size, "a repeated id on #{path}: #{all_ids.tally.select { |_, n| n > 1 }.keys}"
      rows += ids.size
    end
    assert_operator rows, :>, 20
  end

  test "the drawer's list is where a live entry lands, and the activity page's is not" do
    Current.set(presence: "owner") { tasks(:forno).park }
    get dev_session_path

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "turbo-frame#activity_entries tbody#activity_list tr[id^=event_]", minimum: 1

    get activity_path
    assert_select "main tbody#activity_list", count: 0
    assert_select "main tr[id^=event_]", count: 0
    assert_select "main tr[id^=page_event_]", minimum: 1
    assert_select "main tbody tr", text: /Adiou.*TASK-0901/m
  end

  test "gives the stream to no one outside the owner's session" do
    get root_path
    assert_response :unauthorized
    assert_select "turbo-cable-stream-source", count: 0
    assert_select "meta[name='turbo-refresh-method']", count: 0
    assert_no_match STREAM, response.body

    get dev_session_path
    get tasks_path, headers: { "Turbo-Frame" => "jump_results" }
    assert_no_match STREAM, response.body
    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_no_match STREAM, response.body
  end

  test "never puts the stream's name on a JSON or agent face" do
    Brain::BearerAuth.with_tokens("live-agent-token" => { scopes: %w[ read write ] }) do
      get command_probes_path(format: :json), headers: { "Authorization" => "Bearer live-agent-token" }
      assert_response :success
      assert_no_match STREAM, response.body

      get tasks_path(format: :json), headers: { "Authorization" => "Bearer live-agent-token" }
      assert_no_match STREAM, response.body
    end

    get dev_session_path
    get command_probes_path(format: :json)
    assert_no_match STREAM, response.body
  end

  test "refuses a foreign Origin on the socket's address" do
    get dev_session_path

    [ "https://evil.example.com", "null", "http://127.0.0.1:3001", "http://localhost" ].each do |origin|
      get "/cable", headers: UPGRADE.merge("Origin" => origin)

      assert_response :forbidden, origin
    end
  end

  # The socket reads the session the controllers read, from the encrypted cookie the launcher's code set, through the
  # app's own session store: that cookie opens it; no cookie, a forged one or one in plain text does not.
  test "opens the socket on the owner's encrypted session cookie and on no other" do
    get dev_session_path
    owner = cookies["_brain_session"]

    assert connects?(owner)
    assert_not connects?(nil)
    assert_not connects?(owner.reverse)
    assert_not connects?({ "owner" => true }.to_json)
  end

  # Behind ForeignOriginGuard, which leaves the scheme alone, Action Cable's own check refuses a page of the same host
  # served over another scheme: the second layer (spec/01 §8). It answers 404, before any socket opens.
  test "refuses the same host over another scheme with Action Cable's own check" do
    get dev_session_path

    get "/cable", headers: UPGRADE.merge("Origin" => "https://127.0.0.1")

    assert_response :not_found
  end

  private
    # ApplicationCable::Connection behind the cookie and session middleware the app runs, as the socket's request meets
    # them on its way to /cable.
    def connects?(cookie)
      probe = ->(env) do
        ApplicationCable::Connection.new(ActionCable.server, env).connect
        [ 200, {}, [] ]
      rescue ActionCable::Connection::Authorization::UnauthorizedError
        [ 401, {}, [] ]
      end
      store = Rails.application.config.session_store.new(probe, Rails.application.config.session_options)
      env = Rack::MockRequest.env_for("http://127.0.0.1/cable", "HTTP_COOKIE" => cookie && "_brain_session=#{Rack::Utils.escape(cookie)}")

      ActionDispatch::Cookies.new(store).call(env.merge(Rails.application.env_config)).first == 200
    end

    # Portfólio is the processes and opportunities extensions' area (P2-13): its pages are the owner's too while they
    # are on, served by the Core's ExtensionPagesController inside the same layout.
    def turn_on_portfolio
      acting_as(:owner) do
        extensions(:focus).turn_on
        extensions(:processes).turn_on
        extensions(:opportunities).turn_on
        extensions(:opportunity_drive).turn_on
        extensions(:reports).turn_on
        Extension.turn_on("brain2_import")
      end
    end

    # Every page the app serves, read from the routes (RoutePages, #216), Portfólio's with its extensions on.
    def owner_pages
      RoutePages.all
    end
end
