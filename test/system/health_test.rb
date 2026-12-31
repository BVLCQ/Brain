require "application_system_test_case"

# Saúde in a real browser (the owner's pick D of `cfg-saude`, B-07, spec/08 §6): a broken check is a card with its
# fix, "Corrigir tudo o que é seguro" (f) fixes it, and the line of checks in order is open when nothing asks for a fix.
class HealthTest < ApplicationSystemTestCase
  include ConnectedAgent

  setup { reduce_motion }

  test "serves /up health check at the configured desktop viewport" do
    visit rails_health_check_path

    assert_selector "body"
    width = page.evaluate_script("window.innerWidth")
    assert_equal 1440, width
  end

  test "fixes a renamed original from Saúde with its key, and folds every check back into the line in order" do
    connect_agent
    stored = Pathname(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))
    renamed = stored.dirname.join("manual renomeado.md")
    File.rename(stored, renamed)
    visit dev_session_path
    assert_selector "h1", text: "Início"

    visit settings_health_path
    within "[data-health-problems] article[data-check=originals]" do
      assert_selector "h2", text: "Originais"
      assert_text "SRC-0905 (manual-do-forno.md)"
      assert_button "Procurar e devolver"
    end
    assert_no_selector "[data-health-in-order][open]"

    find("body").send_keys("f")

    assert_text "Corrigido 1 item seguro: Originais."
    assert_selector "[data-health-none]", text: "Nenhuma checagem pede conserto."
    assert_selector "[data-health-in-order] li[data-check=originals]", text: "Todos os originais estão na pasta.", visible: :all
    assert stored.file?

    # The fix's answer morphs the page and leaves the line as the owner had it (E-13); a fresh visit opens it.
    visit settings_health_path
    assert_selector "[data-health-in-order][open] li[data-check=originals]", text: "Todos os originais estão na pasta."
  ensure
    FileUtils.rm_f(renamed) if renamed
  end

  test "opens Desinstalar's gate from Instância with u, every item ticked and the data kept" do
    visit dev_session_path
    assert_selector "h1", text: "Início"
    visit settings_instance_path

    find("body").send_keys("u")

    assert_current_path "/configuracoes/instancia/desinstalar"
    within "[data-uninstall-gate]" do
      assert_selector "input[type=checkbox][name='uninstall[items][]']:checked", count: 5
      assert_no_selector "input[name='uninstall[delete_data]']:checked"
      click_link "Cancelar"
    end
    assert_current_path "/configuracoes/instancia"
  end

  test "reads the last page in the browser once Desinstalar is pressed, with what stayed" do
    defaults = [ Uninstall.spawner, Uninstall.availability, Uninstall.systemd, Uninstall.launcher ]
    home = Pathname(Dir.mktmpdir("casa-da-padaria-"))
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd = ->(*, **) { }, -> { true }, -> { false }
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => home.join("dados").to_s }, home:) }
    Memory::Runtime.machine = FakeRuntimeMachine.new(data_dir: home.join("dados").tap(&:mkpath))
    connect_agent
    File.write(File.join(@harness_machine.root, ".claude.json"), "{ cortado")
    visit dev_session_path
    visit settings_instance_uninstall_path

    within("[data-uninstall-gate]") { click_button "Desinstalar" }

    assert_selector "[data-uninstall-started]"
    assert_selector "[data-uninstall-left] li", text: "Claude Code, em ~/.claude.json"
    assert_no_selector "#owner_pages", visible: :all

    page.refresh
    assert_selector "[data-uninstall-started]"
    visit settings_instance_path
    page.go_back
    assert_selector "[data-uninstall-started]"
    assert_no_selector "[data-uninstall-gate]"
  ensure
    Uninstall.spawner, Uninstall.availability, Uninstall.systemd, Uninstall.launcher = defaults
    FileUtils.rm_rf(home) if home
  end

  # A Claude Code connected before Conectar installed hooks (P5-06), as the fixtures' stands: Saúde words the drift in
  # plain words, with no path, and sends the owner to Agentes (B-07).
  test "words an agent connected before the recall hook as drift, in plain words, and points to Agentes" do
    visit dev_session_path
    visit settings_health_path

    within "[data-health-problems] article[data-check=agents]" do
      assert_text /Claude Code: .*o lembrete automático não está na configuração do agente\. /
      assert_text "Na tela Agentes, Desconectar e depois Conectar refazem o que é do Brain"
      assert_no_text @harness_machine.root
      assert_link href: settings_agents_path
    end
  end
end
