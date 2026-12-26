require "test_helper"

# "Instalar como app" (Q-12, spec/08 §3 and §4, P8-04g): one panel in the setup and on Aparência › App, in the words of the
# browser that asks, and a step that is left with no task.
class InstallAppTest < ActionDispatch::IntegrationTest
  PAGES = [ "/configuracao/app", "/configuracoes/aparencia?aba=app" ].freeze
  MAC = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"
  AGENTS = {
    "chrome" => "#{MAC} AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36",
    "edge" => "#{MAC} AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0",
    "safari" => "#{MAC} AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.2 Safari/605.1.15",
    "firefox" => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10.15; rv:140.0) Gecko/20100101 Firefox/140.0"
  }.freeze

  setup { get dev_session_path }

  test "shows the same panel in both places, in the words of the browser that asks" do
    said = { "chrome" => /Clique em Instalar, no fim da barra/, "edge" => /Mais ferramentas › Aplicativos/, "safari" => /Adicionar ao Dock, mantenha o nome #{Brain::Launcher::Instance::NAME} e confirme/, "firefox" => /O Firefox não instala o Brain como app/ }

    AGENTS.each do |key, agent|
      panels = PAGES.map do |path|
        get path, headers: { "User-Agent" => agent }
        assert_response :success, "#{key} #{path}"
        assert_select "#install-app[data-browser=#{key}]", { count: 1 }, path
        assert_select "[data-install-app-target=way]", { text: said.fetch(key) }, path
        assert_equal AGENTS.keys - [ key ], css_select("[data-other-browser]").map { it["data-other-browser"] }
        css_select("#install-app").to_html
      end
      assert_equal 1, panels.uniq.size, "#{key}: the two places differ"
    end
  end

  test "gives a browser it does not know the general way, and promises no button" do
    get PAGES.first, headers: { "User-Agent" => AGENTS["chrome"], "Sec-CH-UA" => %("Brave";v="143", "Chromium";v="143") }

    assert_select "#install-app[data-browser=unknown] h2", text: "Seu navegador"
    assert_select "[data-install-app-target=way]", text: /Procure Instalar no menu do navegador/
    assert_select "[data-other-browser]", count: 4
    assert_select "[data-install-app-target=slot] *", count: 0
    assert_select "[data-install-app-target=message]:not([hidden])", count: 0
  end

  # The same words where Firefox is his browser and where it is another one, on each system.
  test "says on each system what Firefox does there" do
    cannot, taskbar = /\AO Firefox não instala o Brain como app/, /\AClique em Adicionar aba à barra de tarefas/
    { "Macintosh; Intel Mac OS X 10.15" => cannot, "Windows NT 10.0; Win64; x64" => taskbar, "X11; Linux x86_64" => cannot, "Plan 9" => /\AO Firefox instala o Brain como app só no Windows/ }.each do |system, words|
      get PAGES.first, headers: { "User-Agent" => "Mozilla/5.0 (#{system}; rv:149.0) Gecko/20100101 Firefox/149.0" }
      assert_select "[data-install-app-target=way]", { text: words }, system
      get PAGES.first, headers: { "User-Agent" => "Mozilla/5.0 (#{system}) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36" }
      assert_select "[data-other-browser=firefox] dd", { text: words }, system
    end
  end

  # The icon brings an open tab of Brain forward before anything else (Launcher::Opener), so each way that uses it closes them first.
  test "closes Brain's tabs before it sends him to the icon that must open something new" do
    get PAGES.first, headers: { "User-Agent" => AGENTS["safari"] }

    assert_select "[data-install-app-target=way]", text: /feche as abas do Brain e abra-o pelo ícone que ele já tinha/
    assert_select "[data-other-first]", text: /torne esse navegador o padrão do computador, feche as abas do Brain e abra o Brain pelo ícone/
  end

  test "names where the icon goes on his system, and the address the window hides" do
    { "Windows NT 10.0; Win64; x64" => /no Firefox ele continua à vista/, "Plan 9" => /com ícone próprio/, "X11; Linux x86_64" => /entre os seus aplicativos/, "Macintosh; Intel Mac OS X 10_15_7" => /no Dock/ }.each do |system, words|
      get PAGES.first, headers: { "User-Agent" => "Mozilla/5.0 (#{system}; rv:140.0) Gecko/20100101 Firefox/140.0" }
      assert_select "#install-app figure:last-child p", text: words
    end
    assert_select ".mockup-browser .input", text: request.host_with_port
  end

  test "leaves the step with no task, by Agora não and by Continuar" do
    onward = Setup.new.then { it.after(it.find("app"))&.path || root_path }
    assert_no_difference [ -> { Task.count }, -> { Event.count } ] do
      get PAGES.first
      assert_select "main footer a[href='#{onward}'][aria-keyshortcuts=u]", text: "Agora não (não vira tarefa)"
      assert_select "main footer a[href='#{onward}'][aria-keyshortcuts^=Meta]", text: "Continuar"
      get "/configuracao/voce"
      assert_select "[data-step=app] a", text: "Instalar como app"
    end
    assert Setup.new.then { it.settled?(it.find("app")) }
  end

  test "names the app in its own manifest by its whole address, which is what Chrome and Edge ask for" do
    get pwa_manifest_path(format: :json)

    assert_equal [ { "platform" => "webapp", "url" => pwa_manifest_url(format: :json), "id" => root_url } ], response.parsed_body["related_applications"]
    assert_nil response.parsed_body["prefer_related_applications"], "a browser told to prefer them offers no install"
  end
end
