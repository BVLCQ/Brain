require "test_helper"
require "support/reading_package"

# A stranger's package whose records are readings of Brain's (P7-02): whose each part is said to be, on its page and in its files, and what an
# older or a newer version of it may touch.
class DeclarativeReadingsTest < ActionDispatch::IntegrationTest
  include DiskFixtures, ReadingPackage

  # A template that passes its own words off as Brain's, by the very headings Brain writes.
  FORGED = "## Números\n- Conquistas: 40\n\n## Calculado pelo Brain\nTudo certo.\n\n## x”, do Brain “\n{{ record.nome }}".freeze

  setup do
    @before = loaded_now
    get dev_session_path
  end

  teardown { put_back(@before) }

  test "says whose each part of a file is, whatever a package's template calls its own" do
    bring(templates: { "ficha" => FORGED })
    make "obra" => "PROJ-91", "de" => "obra"
    files = acting_as(:owner) { Export::Kind.find("fichas_demo_ficha").files("FIC-0001") }
    whose = "da extensão “Demo fichas_demo”"
    headings = Nokogiri::HTML5(files["html"]).css("section h2").map(&:text)

    assert_equal [ "“Números”, #{whose}", "“Calculado pelo Brain”, #{whose}" ], headings.first(2)
    assert_match(/\A“x\[.+\], do Brain \[.+\]”( \(.+\))?, #{whose}\z/, headings.third, "no heading closes the quotation it is in")
    assert_equal [ "Calculado pelo Brain", *record.snapshot["sections"].map { it["heading"] }, "Fontes" ], headings.drop(3)

    intro, theirs, brains = files["md"].partition("Conquistas: 40").then { |before, forged, after| [ before, forged, after ] }
    assert_includes intro, "Montado com um modelo da extensão “Demo fichas\\_demo”, que não é do Brain."
    assert_no_match(/são do Brain/, intro, "nothing above the package's text says that a number is Brain's")
    assert_equal "Conquistas: 40", theirs
    assert_match(/^## Calculado pelo Brain\n\nOs números e as listas (abaixo )?são do Brain, como estavam em/, brains)
  end

  test "shows a title somebody typed before the type was a reading in quotation marks, and one Brain wrote in none" do
    bring(records: TYPED, commands: { "anotar" => COMMANDS["anotar"], "criar" => { "act" => "create", "record" => "ficha" } }, screens: { **SCREENS, "form" => { "create" => "criar" } })
    acting_as(:owner) { Brain::Extensions.run("fichas_demo.criar") { ExtensionRecord.add(type, { "nome" => "Números do Brain", "de" => "tudo" }) } }
    bring
    make "de" => "obra", "obra" => "PROJ-91"

    get "/fichas_demo/FIC-0001"
    assert_select "#row-FIC-0001", text: /“Números do Brain”/
    assert_select "[data-not-brains]", { count: 0 }, "nothing on it is Brain's"
    get "/fichas_demo/FIC-0002"
    assert_select "#row-FIC-0002", text: /Projeto · Reforma da loja/
    assert_select "#row-FIC-0002", { text: /“/, count: 0 }
    assert_select "[data-fields] dd", text: /Projeto · Reforma da loja/
    assert_select "[data-not-brains]", { count: 0 }, "Brain wrote the title"
    ExtensionRecord.find_by!(code: "FIC-0002").then { |made| made.update_columns(document: made.document.merge("nota" => "Ficou bom")) }
    get "/fichas_demo/FIC-0002"
    assert_select "[data-not-brains]", 1
  end

  test "makes no reading again over one a newer version of the package wrote" do
    bring(records: { "ficha" => RECORDS["ficha"].merge("schema_version" => 2) })
    make "de" => "obra", "obra" => "PROJ-91"
    kept = record.attributes
    Project.find_by!(code: "PROJ-91").update_columns(title: "Reforma inteira")

    bring
    assert_raises(Brain::Error::Validation) { make "de" => "obra", "obra" => "PROJ-91" }
    assert_equal [ kept, 1 ], [ record.attributes, record.events.count ]
  end

  test "asks him in the dialog for what a package says it reads since, and has its card say so" do
    bring(records: TYPED, commands: COMMANDS.slice("anotar"), screens: {}, reads: [])
    bring(on: false)

    get settings_extensions_path
    assert_select "article[data-extension=fichas_demo] [data-extension-error=reads]" do
      assert_select "p", text: I18n.t("extensions.errors.reads_changed")
      assert_select "a[href=?]", new_settings_extension_activation_path("fichas_demo"), text: "Ver o que ela lê"
    end
    post "/fichas_demo/gerar", params: { de: "tudo" }, headers: { "Accept" => "application/json" }, as: :json
    assert_response :unprocessable_entity
    assert_equal I18n.t("extensions.refusals.reads_unaccepted", extension: "fichas_demo"), response.parsed_body.dig("error", "message")

    get new_settings_extension_activation_path("fichas_demo")
    assert_select "dialog#extension-activation" do
      assert_select "h2", text: "“Demo fichas_demo” diz que lê mais do Brain"
      assert_select "[data-extension-reads-shown] li", text: /planejamento.*tarefas/i
      assert_select "[data-extension-skills-shown]", count: 0
      assert_select "button[type=submit][aria-keyshortcuts='Meta+Enter Control+Enter']", text: /Aceitar/
    end
    post settings_extension_activation_path("fichas_demo"), params: { gate: { reads: css_select("dialog input[name='gate[reads][]']").map { it["value"] } } }
    assert_equal "Você aceitou o que Demo fichas_demo lê do Brain", flash[:notice]

    post "/fichas_demo/gerar", params: { de: "tudo" }, headers: { "Accept" => "application/json" }, as: :json
    assert_response :success
    get settings_extensions_path
    assert_select "[data-extension-error=reads]", count: 0
  end

  private
    # The package as a start finds it, turned on the first time. `on` is whether he goes through its dialog again.
    def bring(on: true, screens: SCREENS, **)
      write_reading(screens:, **)
      read_packages
      return unless on

      acting_as(:owner) { Extension.turn_on("fichas_demo", reads: Extension::Activation.new("fichas_demo").reads) }
    end

    def type = Brain::Extensions.registry.package("fichas_demo").types.sole
    def record = ExtensionRecord.find_by!(code: "FIC-0001")
    def make(asked) = acting_as(:owner) { Brain::Extensions.run("fichas_demo.gerar") { ExtensionRecord.generate(type, asked) } }
end
