require "test_helper"

# The installable app (Q-12, spec/08 §3; P8-03): Rails' manifest and service worker, and the offline page the worker
# keeps. All three answer without a session, because a browser fetches the manifest with no cookies and the worker
# fetches the offline page the same way, and none of them shows anything of the owner's.
class InstallableAppTest < ActionDispatch::IntegrationTest
  test "serves the manifest without a session: Brain 3, Brain 2's icon, a window of its own, from the root" do
    get pwa_manifest_path(format: :json)

    assert_response :success
    manifest = response.parsed_body
    assert_equal Brain::Launcher::Instance::NAME, manifest["name"]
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
    assert_select "meta[http-equiv=refresh][content='5']"
    assert_select "link[rel=stylesheet]"
    assert_select "nav", count: 0
    assert_select "aside", count: 0
    assert_no_match(/Forno|Marina|TASK-|GOAL-/, response.body)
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
end
