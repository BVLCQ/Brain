require "test_helper"
require_relative "../support/fake_launcher_runner"

# The installable app (Q-12, spec/08 §3; P8-03): Rails' manifest and service worker, and the offline page the worker
# keeps. All three answer without a session, because a browser fetches the manifest with no cookies and the worker
# fetches the offline page the same way, and none of them shows anything of the owner's.
class InstallableAppTest < ActionDispatch::IntegrationTest
  test "serves the manifest without a session: Brain 3, Brain 2's icon, a window of its own, from the root" do
    get pwa_manifest_path(format: :json)

    assert_response :success
    manifest = response.parsed_body
    assert_equal "Brain 3", manifest["name"]
    assert_equal "Brain 3", manifest["short_name"]
    assert_equal [ "standalone", "/", "/", "/" ], manifest.values_at("display", "start_url", "scope", "id")
    assert_equal [ [ "/icon.png", "512x512" ] ], manifest["icons"].map { it.values_at("src", "sizes") }
    manifest["icons"].each do |icon|
      assert_equal "image/png", icon["type"]
      size = icon["sizes"].split("x").first.to_i
      png = Rails.root.join("public", icon["src"].delete_prefix("/")).binread
      assert_equal [ size, size ], png[16, 8].unpack("NN"), "#{icon["src"]} is not #{icon["sizes"]}"
    end
    assert_equal Brain::Launcher::Icon::ICON_PNG, Rails.root.join("public/icon.png"), "the installed app's icon is not the launcher's"
  end

  test "after the switch from Brain 2 the manifest and the way to install say Brain, for the same app" do
    get pwa_manifest_path(format: :json)
    before = response.parsed_body
    @health_machine.data_dir.join("brain2-switch/0001").tap(&:mkpath).join("journal.json").write(%({"names_at":"x"}))
    get pwa_manifest_path(format: :json)
    assert_equal before.merge("name" => "Brain", "short_name" => "Brain"), response.parsed_body

    get dev_session_path
    get "/configuracoes/aparencia?aba=app"
    assert_select "#install-app .mockup-window .font-semibold", text: "Brain"
  end

  test "links the manifest from every page, signed in or not" do
    get "/"
    assert_select "link[rel=manifest][href='#{pwa_manifest_path(format: :json)}']"

    get dev_session_path
    get "/"
    assert_select "link[rel=manifest][href='#{pwa_manifest_path(format: :json)}']"
  end

  test "serves a service worker that keeps only the offline page and its stylesheets, and shows it only on a network error" do
    get pwa_service_worker_path(format: :js)

    assert_response :success
    assert_equal "text/javascript", response.media_type
    worker = response.body
    assert_includes worker, %(const OFFLINE = "#{offline_path}")
    assert_includes worker, %(const CACHE = "brain-offline-#{Brain::Constants::VERSION}")
    assert_includes worker, "fetch(request).catch(() => caches.match(OFFLINE))"
    assert_equal 2, worker.scan("cache.put(").size + worker.scan("cache.addAll(").size, "the worker keeps more than the offline page and its stylesheets"
    assert_includes worker, "cache.put(OFFLINE, page)"
    assert_includes worker, "cache.addAll(sheets)"
    refute_match(/\bcaches?\.(?:add|put)\((?!OFFLINE|sheets)/, worker)
  end

  test "shows the offline page without a session, in pt-BR, with no shell and nothing of the owner's" do
    get offline_path

    assert_response :success
    assert_select "title", "O Brain está parado"
    assert_select "h1", "O Brain está parado"
    assert_select "p", /Abra o Brain pelo ícone do app para ligá-lo de novo/
    assert_asks_for_brain_by_itself
    assert_select "link[rel=stylesheet]"
    assert_select "nav", count: 0
    assert_select "aside", count: 0
    assert_no_match(/Forno|Marina|TASK-|GOAL-/, response.body)
  end

  # B-19: whoever uses the window alone starts Brain from it (P8-03b).
  test "offers to start Brain where this computer knows the address, by a link the worker's page can hold" do
    @health_machine.start_address = "brain-abcdefghijkl"
    get offline_path

    assert_select "a[href='brain-abcdefghijkl:'][autofocus][target=start]", text: "Ligar o Brain", count: 1
    assert_select "iframe[name=start][hidden]", count: 1
    assert_match(/frame-src brain-abcdefghijkl:(;|\z)/, response.headers["Content-Security-Policy"])
    assert_select "p", /O navegador pode perguntar se deve abrir outro programa/
    assert_select "p", /abra o Brain pelo ícone que veio com a instalação/
    assert_asks_for_brain_by_itself
    assert_select "main script, main button, main form", count: 0

    get pwa_service_worker_path(format: :js)
    assert_includes response.body, %(const CACHE = "brain-offline-#{Brain::Constants::VERSION}-brain-abcdefghijkl"), "the window would keep the page it had"
  end

  test "offers no press where nothing would answer it: a checkout, the demo, an install the system refused" do
    get offline_path

    assert_select "main a, iframe", count: 0
    assert_match(/frame-src 'none'/, response.headers["Content-Security-Policy"])
    assert_select "p", /Abra o Brain pelo ícone do app/
  end

  test "looks for the address in this Brain's own data folder, never in the installed one's" do
    Dir.mktmpdir("brain-window-") do |dir|
      machine = Health::Machine.new
      machine.define_singleton_method(:data_dir) { Pathname(dir) }
      assert_nil machine.start_address

      instance = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => dir }, home: Pathname(dir))
      link = Brain::Launcher::StartLink.new(instance, runner: FakeLauncherRunner.new { |argv| argv[1] == "query" ? "#{link.desktop_entry.basename}\n" : true })
      link.register
      assert_equal link.address, machine.start_address
      assert_match(/\Abrain-/, machine.start_address)
    end
  end

  test "shows the same offline page to the owner: it has no shell to show" do
    get dev_session_path
    get offline_path

    assert_response :success
    assert_select "#main", count: 0
  end

  test "registers the service worker from the app's script, at the root's scope" do
    script = Rails.root.join("app/javascript/application.js").read

    assert_includes script, %(navigator.serviceWorker.register("#{pwa_service_worker_path(format: :js)}", { scope: "/" }))
  end

  private
    # A page that reloads itself on a clock takes the focus and the reader's place with it (WCAG 2.2.1): it asks, and moves once Brain answers.
    def assert_asks_for_brain_by_itself
      assert_select "head > meta[http-equiv=refresh]", count: 0
      assert_match %r{<noscript><meta http-equiv="refresh" content="5"></noscript>}, response.body
      assert_match(/script nonce="[^"]+"[^>]*>.*fetch\("#{Regexp.escape(offline_path)}".*location\.replace\(wanted\)/m, response.body)
      assert_no_match(/location\.reload/, response.body, "it would send again the form that led here")
    end
end
