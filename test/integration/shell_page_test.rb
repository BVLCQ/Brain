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
    def sign_in_as_owner
      get dev_session_path
    end
end
