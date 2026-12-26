# frozen_string_literal: true

require "test_helper"
require "json"

# docs/board/README.md: a change that adds or changes a page, a flow or a behaviour updates board.json in the same
# PR. These checks pin the board to spec/08's installable app (§3, Q-12) and setup wizard (§4, B-13).
class BoardTest < ActiveSupport::TestCase
  BOARD = Rails.root.join("docs/board/board.json")
  SPEC = Rails.root.join("docs/spec/08-install-and-operations.md")
  WIZARD_TITLE = /\AConfiguração (\d+) · /

  def setup
    @board = JSON.parse(BOARD.read)
    @screens = @board.fetch("screens").index_by { |screen| screen.fetch("id") }
  end

  def layout_text(screen)
    screen.fetch("layout").flat_map { |block| [ block["text"], *block["items"] ] }.compact.join("\n")
  end

  # Brain 2 step ids from spec/08 §4's table, in the spec's order.
  def spec_wizard_ids
    section = SPEC.read[/^## 4\. The setup wizard.*?(?=^## 5\.)/m]
    section.scan(/^\| [^|]+ \| [^|(]+\(`([a-z]+)`/).flatten
  end

  test "spec/08's wizard step \"Instalar como app\" has a live w-app screen" do
    assert_includes spec_wizard_ids, "app"
    screen = @screens["w-app"]

    assert screen, "board.json has no w-app screen"
    assert_equal "/configuracao/app", screen["route"]
    assert_equal "live", screen["status"]
    assert_match(/\AConfiguração \d+ · Instalar como app\z/, screen["title"])
    text = layout_text(screen)
    %w[Chrome Safari Edge Firefox Agora].each { |word| assert_includes text, word }
    assert_includes text, "não instala"
  end

  test "the board's wizard screens follow spec/08's step order and are numbered without a gap" do
    wizard = @board.fetch("screens").select { |screen| screen["title"].match?(WIZARD_TITLE) }
    numbers = wizard.map { |screen| screen["title"][WIZARD_TITLE, 1].to_i }
    board_ids = wizard.map { |screen| screen["id"].delete_prefix("w-") }

    assert_equal (1..wizard.size).to_a, numbers
    assert_equal spec_wizard_ids & board_ids, board_ids
  end

  test "Configurações › Aparência offers installing Brain as an app" do
    assert_includes layout_text(@screens.fetch("cfg-aparencia")), "Instalar o Brain como app"
  end

  test "the reader's reveal is \"Mostrar na pasta\" on every system (O-08)" do
    @board.fetch("screens").each do |screen|
      assert_no_match(/Mostrar no Finder/, [ layout_text(screen), *screen["rules"] ].join("\n"), screen["id"])
    end
    assert_includes layout_text(@screens.fetch("leitor")), "Mostrar na pasta"
  end

  test "areas are edited only in Configurações › Perfil › Áreas (O-01)" do
    areas = @screens.fetch("areas")

    assert_empty areas.fetch("layout").first.fetch("items"), "the Portfólio's Áreas tab must not create areas"
    assert_includes layout_text(areas), "Configurações › Perfil › Áreas"
    %w[Áreas Nova\ área].each { |word| assert_includes layout_text(@screens.fetch("cfg-perfil")), word }
  end

  test "the pages and actions the wireframe's rulings add are on the board (O-02, O-03, O-04, O-09)" do
    assert_includes layout_text(@screens.fetch("ir-para")), "Perguntar ao Brain"
    assert_includes layout_text(@screens.fetch("cfg-instancia")), "Importar do Brain 2"
    { "perguntar" => "/", "relatorios" => "/relatorios", "cfg-atalhos" => "/configuracoes/atalhos" }.each do |id, route|
      screen = @screens[id]

      assert screen, "board.json has no #{id} screen"
      assert_equal route, screen["route"]
      assert_equal "planned", screen["status"]
    end
  end

  test "the board has no feedback screen, Sugestões door or GitHub connection (P-07)" do
    assert_nil @screens["cfg-sugestoes"], "P-07 removed Configurações › Sugestões"
    @board.fetch("screens").each do |screen|
      assert_no_match(%r{/configuracoes/sugestoes}, screen["route"].to_s, screen["id"])
    end
    assert_no_match(/Sugestões/, layout_text(@screens.fetch("cfg-portas")))
    conexoes = @screens.fetch("cfg-conexoes")
    assert_no_match(/GitHub/, [ conexoes["purpose"], *conexoes["rules"], layout_text(conexoes) ].join("\n"))
    assert_includes layout_text(conexoes), "Google"
  end

  test "the sign-in page is live on the board with its real route and pt-BR copy" do
    screen = @screens.fetch("entrar")
    text = layout_text(screen)

    assert_equal "/session/new", screen["route"]
    assert_equal "live", screen["status"]
    assert_equal({ controller: "sessions", action: "create" },
      Rails.application.routes.recognize_path(screen["route"], method: :get))
    %w[title body].each { |key| assert_includes text, I18n.t("sessions.required.#{key}", locale: :"pt-BR") }
    assert_no_match(/expirado/, [ text, *screen["states"] ].join("\n"))
  end

  test "the styleguide is live on the board as a development-only page" do
    screen = @screens.fetch("styleguide")

    assert_equal "/styleguide", screen["route"]
    assert_equal "live", screen["status"]
    assert_equal({ controller: "styleguides", action: "show" },
      Rails.application.routes.recognize_path(screen["route"], method: :get))
    assert screen["rules"].any? { it.match?(/development and test only/i) }
    text = layout_text(screen)
    I18n.t("styleguides.show.sections", locale: :"pt-BR").each_value { assert_includes text, it }
  end

  test "the installed app's offline page is on the board" do
    offline = @board.fetch("screens").find { |screen| layout_text(screen).include?("O Brain está parado") }

    assert offline, "board.json has no screen for the PWA offline page"
    assert_equal "planned", offline["status"]
  end
end
