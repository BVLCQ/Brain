require "test_helper"

# The owner's session (spec/01 §8, L-02): the launcher's one-time code, the development sign-in and the preview switch.
class OwnerSessionTest < ActionDispatch::IntegrationTest
  class PresencesController < ApplicationController
    def show
      render plain: Current.presence.to_s
    end
  end

  setup do
    @data_dir = Dir.mktmpdir
    @previous_data_dir = ENV["BRAIN_DATA_DIR"]
    ENV["BRAIN_DATA_DIR"] = @data_dir
  end

  teardown do
    @previous_data_dir ? ENV["BRAIN_DATA_DIR"] = @previous_data_dir : ENV.delete("BRAIN_DATA_DIR")
    FileUtils.remove_entry(@data_dir)
  end

  test "exchanges the launcher's code for the owner's session" do
    get new_session_path(code: LaunchCode.mint)

    assert_redirected_to "/"
    get command_probes_path
    assert_response :success
  end

  test "opens its own address once more before it spends the code, when the browser comes from elsewhere" do
    code = LaunchCode.mint
    get new_session_path(code:, to: "update"), headers: { "Sec-Fetch-Site" => "cross-site" }

    assert_response :success
    assert_dom "meta[http-equiv=refresh][content=?]", "0;url=#{new_session_path(code:, to: "update")}"
    assert_equal [ "no-store", "no-referrer" ], response.headers.values_at("cache-control", "referrer-policy")
    get command_probes_path
    assert_response :unauthorized

    get new_session_path(code:, to: "update"), headers: { "Sec-Fetch-Site" => "same-origin" }
    assert_redirected_to settings_update_path
  end

  test "sends the owner to Atualização when the launcher says so, and to nowhere else it names" do
    get new_session_path(code: LaunchCode.mint, to: "update")
    assert_redirected_to settings_update_path

    get new_session_path(code: LaunchCode.mint, to: "https://evil.example.com/")
    assert_redirected_to "/"
  end

  test "answers every response with the version that serves it, which the updater checks on /up" do
    get rails_health_check_path

    assert_equal Brain::Constants::VERSION, response.headers["X-Brain-Version"]
  end

  test "sets the session cookie HttpOnly and SameSite=Strict" do
    get new_session_path(code: LaunchCode.mint)

    cookie = session_cookie
    assert cookie, "no session cookie was set"
    assert_match(/;\s*httponly/i, cookie)
    assert_match(/;\s*samesite=strict/i, cookie)
  end

  # B-19: the window of the installed app opens signed in after the browser was closed, with no other icon first.
  test "keeps the owner signed in after the browser is closed, until 400 days after his last change" do
    travel_to Time.zone.local(2026, 12, 29, 12) do
      get new_session_path(code: LaunchCode.mint)

      expires = Time.httpdate(session_cookie[/;\s*expires=([^;]+)/i, 1])
      assert_in_delta 400.days.from_now, expires, 1.minute
    end

    kept = cookies["_brain_session"]
    { 399 => :success, 401 => :unauthorized }.each do |days, answer|
      travel_to Time.zone.local(2026, 12, 29, 12) + days.days do
        reset!
        get "/", headers: { "Cookie" => "_brain_session=#{Rack::Utils.escape(kept)}" }
        assert_response answer
      end
    end
  end

  # The toast rides this cookie from the save to the next page. A request that left before the save, answered after it,
  # would put the older session back over the toast (#104).
  test "sends the session cookie only when the request changed the session, so a slower answer never takes a toast away" do
    get new_session_path(code: LaunchCode.mint)
    get edit_task_path("TASK-0901")
    before = cookies["_brain_session"]
    get form_preview_path(format: :json), params: { kind: "effort", text: "2h" }
    assert_response :success
    assert_nil session_cookie, "a preview changed nothing"
    get tasks_path
    assert_nil session_cookie, "a page with no toast changed nothing"

    patch task_path("TASK-0901"), params: { task: { effort: "2h" } }
    assert session_cookie, "the save put its toast in the session"
    after = cookies["_brain_session"]
    cookies["_brain_session"] = before
    get form_preview_path(format: :json), params: { kind: "effort", text: "2h" }
    assert_nil session_cookie, "the preview that left before the save"

    cookies["_brain_session"] = after
    get task_path("TASK-0901")
    assert_select "#toasts .alert", text: /TASK-0901 atualizada/
    assert session_cookie, "the page that showed the toast took it out of the session"
    get task_path("TASK-0901")
    assert_select "#toasts .alert", count: 0
  end

  test "refuses a code already used" do
    code = LaunchCode.mint
    get new_session_path(code:)
    reset!

    get new_session_path(code:)

    assert_response :unauthorized
    get command_probes_path
    assert_response :unauthorized
  end

  test "refuses a wrong code and burns the real one" do
    code = LaunchCode.mint

    get new_session_path(code: "#{code}x")
    assert_response :unauthorized
    get command_probes_path
    assert_response :unauthorized

    get new_session_path(code:)
    assert_response :unauthorized
  end

  test "refuses a missing code" do
    LaunchCode.mint

    get new_session_path

    assert_response :unauthorized
    assert_select "h1", I18n.t("sessions.required.title")
    assert LaunchCode.path.exist?
  end

  test "signs the demo owner in at /dev/session in development and test" do
    get dev_session_path

    assert_redirected_to "/"
    assert_match(/;\s*samesite=strict/i, session_cookie)
    get command_probes_path
    assert_response :success
  end

  test "keeps the owner's pages behind the session" do
    get command_probes_path

    assert_response :unauthorized
    assert_select "h1", I18n.t("sessions.required.title")
    assert_select "p", I18n.t("sessions.required.body")
  end

  test "lets no forged bearer header past the owner's pages" do
    get command_probes_path, headers: { "Authorization" => "Bearer forjado" }

    assert_response :unauthorized
  end

  test "answers JSON with neither a session nor a valid token as unauthorized" do
    get command_probes_path(format: :json), headers: { "Authorization" => "Bearer forjado" }

    assert_response :unauthorized
    body = JSON.parse(response.body)
    refute body["ok"]
    assert_equal "unauthorized", body.dig("error", "code")
    assert_equal I18n.t("sessions.required.body"), body.dig("error", "message")
  end

  test "gives the owner's presence to a request on the owner's session" do
    with_presence_routes do
      get "/presence"
      assert_response :unauthorized

      get "/session/new", params: { code: LaunchCode.mint }
      get "/presence"
      assert_equal "owner", response.body
    end
  end

  test "signs the demo owner in on arrival when the preview switch is on" do
    with_preview do
      get command_probes_path
      assert_response :success
      assert_match(/;\s*samesite=strict/i, session_cookie)
    end
  end

  test "keeps the preview switch off unless BRAIN_PREVIEW is set" do
    refute Rails.configuration.x.preview
  end

  private
    def session_cookie
      Array(response.headers["set-cookie"]).flat_map { it.split("\n") }.find { it.start_with?("_brain_session=") }
    end

    def with_preview
      before = Rails.configuration.x.preview
      Rails.configuration.x.preview = true
      yield
    ensure
      Rails.configuration.x.preview = before
    end

    def with_presence_routes(&)
      with_routing do |routes|
        routes.draw do
          get "session/new" => "sessions#create"
          get "presence" => "owner_session_test/presences#show"
        end

        yield
      end
    end
end
