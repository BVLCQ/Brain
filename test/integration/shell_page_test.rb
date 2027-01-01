require "test_helper"

# The frame around every page (spec/04 §3, P2-03): rendered from lib/nav.rb, with the review count, the owner, one
# status per dependency and the version; and nothing of it before the owner's session.
class ShellPageTest < ActionDispatch::IntegrationTest
  test "asks for the owner's session before showing anything" do
    [ root_path, activity_path ].each do |path|
      get path

      assert_response :unauthorized
      assert_select "nav", count: 0
      assert_select "#activity", count: 0
      assert_select "h1", text: I18n.t("sessions.required.title")
    end
  end

  test "renders the sidebar once, from the nav registry, with one h1" do
    sign_in_as_owner
    get root_path

    assert_response :success
    assert_select "h1", count: 1, text: "Início"
    assert_select "nav[aria-label=?]", "Áreas", count: 1 do
      assert_select "a[href]", count: Nav.entries.size
      Nav.entries.each { |entry| assert_select "a[href=?]", entry.path, count: 1, text: /#{I18n.t(entry.label)}/ }
      assert_select "a[aria-current=page][href=?]", "/", count: 1
    end
  end

  test "shows each area's number key beside it" do
    sign_in_as_owner
    get root_path

    Nav.entries.select(&:number).each do |entry|
      assert_select "nav a[href=?] [data-nav-number]", entry.path, text: entry.number
    end
    assert_select "nav [data-nav-number]", count: Nav.entries.count(&:number)
  end

  test "badges Revisão with the review queue's count" do
    sign_in_as_owner
    get root_path

    total = ReviewQueue.new.total
    assert_operator total, :>, 0, "the fixtures have items waiting in Revisão"
    assert_select "nav a[href=?] .badge", "/revisao", text: total.to_s, count: 1
    assert_select "nav .badge", count: 1
  end

  test "shows the owner, the dependencies' status dots, the theme switch and the version" do
    sign_in_as_owner
    get root_path

    assert_select "aside" do
      assert_select "*", text: Person.owner.name
      assert_select "[data-status=memory] .status", count: 1
      assert_select "[data-status=agent] .status", count: 1
      assert_select "form[action='/configuracoes/aparencia/tema'] button[type=button][data-action~='theme#toggle'][data-theme-target=button]", count: 1
      assert_select "a[href=?]", Nav::NEWS_PATH, text: "#{Brain::Constants::VERSION} · Novidades"
    end
  end

  # By the watch's note alone (Services::Watch): WebMock stubs nothing here, so a page that asked the server would fail.
  test "says on the foot how the memory was when last looked at, and leads to where it is put right" do
    extensions(:hindsight).update!(enabled: true)
    sign_in_as_owner

    assert_memory_line({ "checked_at" => Time.current.iso8601 }, "memória ligada", dot: "success")
    { { "problem" => "server_stopped" } => "memória não responde", { "problem" => "server_missing" } => "memória não instalada",
      { "problem" => "lm_studio_stopped" } => "memória pede atenção" }.each do |watch, words|
      assert_memory_line watch, words, leads: settings_health_path, dot: "warning"
    end
    [ {}, { "checked_at" => 1.hour.ago.iso8601 }, { "checked_at" => Time.current.iso8601, "off" => true } ].each do |watch|
      assert_memory_line watch, "memória não conferida", leads: settings_health_path, dot: "neutral"
    end

    MemorySetup.create!(mode: "none")
    assert_memory_line({ "problem" => "server_stopped" }, "memória desligada", dot: "neutral")
    assert_equal 0, EgressEntry.count
  end

  test "says on the foot how a server that is not Brain's was, and leads to Memória" do
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed", consents: { "server" => { "at" => "2026-12-14T10:00:00-03:00", "url" => "https://memoria.forno-demo.example", "bank" => "brain-0123456789ab", "here" => { "mode" => "embed" } } })
    sign_in_as_owner

    assert_memory_line({ "other" => "unanswered" }, "memória não responde", leads: settings_memory_path, dot: "warning")
    assert_memory_line({}, "memória não conferida", leads: settings_memory_path, dot: "neutral")
    assert_equal 0, EgressEntry.count
  end

  test "draws the page over a note of the memory's that cannot be read" do
    extensions(:hindsight).update!(enabled: true)
    sign_in_as_owner
    file = Memory::Runtime.machine.data_dir.join(Memory::Runtime::State::FILE_NAME)
    FileUtils.rm_rf(file)
    file.mkpath

    assert_equal 1, capture_error_reports(Errno::EISDIR) { get root_path }.size
    assert_response :success
    assert_select "[data-status=memory]", text: "memória não conferida"
  ensure
    FileUtils.rm_rf(file) if file
  end

  test "renders the shell before the owner's record exists" do
    Person.where(owner: true).update_all(owner: false)
    sign_in_as_owner

    [ root_path, activity_path ].each do |path|
      get path

      assert_response :success
      assert_select "nav[aria-label=?]", "Áreas", count: 1
      assert_select "aside [data-status=memory] .status", count: 1
      assert_select "aside a[href=?]", Nav::NEWS_PATH, text: /#{Regexp.escape(Brain::Constants::VERSION)}/
    end
  end

  test "escapes the agent's name in its status" do
    harnesses(:claude_code).update!(name: "<script>alert(1)</script>")
    sign_in_as_owner
    get root_path

    assert_select "[data-status=agent]", text: /<script>alert\(1\)<\/script>/
    assert_select "aside script", count: 0
  end

  test "frames the page with the banner slot, the toasts and the activity drawer" do
    sign_in_as_owner
    get root_path

    assert_select "header #banner", count: 1
    assert_select "#toasts[aria-live=polite]", count: 1
    assert_select "#activity turbo-frame#activity_entries[src=?][loading=lazy]", activity_path, count: 1
    assert_select "button[aria-controls=activity]", count: 1
  end

  test "lists the newest events in the activity drawer, each with its Desfazer when it takes one" do
    Current.set(presence: "owner") { tasks(:forno).park }
    sign_in_as_owner

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    assert_response :success
    assert_select "turbo-frame#activity_entries tbody tr", minimum: 1
    assert_select "turbo-frame#activity_entries tbody tr:first-child", text: /Você.*Adiou.*TASK-0901/m
    assert_select "turbo-frame#activity_entries tbody tr:first-child form[action=?][data-turbo-frame=_top] button", event_undo_path(tasks(:forno).events.sole), text: "Desfazer"
    assert_select "turbo-frame#activity_entries details summary", text: "detalhes"
  end

  test "teaches what the drawer will show while nothing has happened" do
    sign_in_as_owner

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    assert_select "turbo-frame#activity_entries tbody tr", count: 0
    assert_select "turbo-frame#activity_entries [data-empty]", text: "#{I18n.t("activities.entries.empty")} #{I18n.t("activities.entries.empty_next")}"
  end

  test "keeps the styleguide on its own layout" do
    sign_in_as_owner
    get styleguide_path

    assert_select "nav[aria-label=?]", "Áreas", count: 0
  end

  private
    def assert_memory_line(watch, words, dot:, leads: nil)
      Memory::Runtime::State.new(Memory::Runtime.machine.data_dir).update(watch:)
      get root_path

      assert_select "[data-status=memory]", { text: words, count: 1 }, watch.inspect
      assert_select "[data-status=memory] .status-#{dot}", { count: 1 }, watch.inspect
      assert_equal [ leads ].compact, css_select("[data-status=memory] a").map { it["href"] }, watch.inspect
    end

    def sign_in_as_owner
      get dev_session_path
    end
end
