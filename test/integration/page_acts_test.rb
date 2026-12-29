require "test_helper"
require "support/reading_package"

# What an extension that is on offers on a person's and on a project's page (P7-02c, ADR-0030 item 70): one press asks Brain for its reading
# of whom or what the page shows, and lands on it. For `reports`, whose words are Brain's, and for any stranger's package.
class PageActsTest < ActionDispatch::IntegrationTest
  include DiskFixtures, ReadingPackage

  PAGES = { "person" => "gerar", "project" => "gerar" }.freeze
  HOSTILE = "<b>x</b> & código".freeze

  setup do
    @before = loaded_now
    get dev_session_path
  end

  teardown { put_back(@before) }

  test "makes the report of the person whose page it is, and lands on it" do
    turn_on "reports"
    get "/pessoas/caio-demo"
    assert_equal [ "Gerar relatório", "t" ], [ act.text.squish, act["aria-keyshortcuts"] ], "its words are Brain's, in no quotation marks"
    assert_equal %w[ span ], act.children.map(&:name), "its words are one item of the button, which would set a gap between two"
    assert_equal({ "tipo" => "pessoa", "pessoa" => "caio-demo" }, asked)

    press
    assert_redirected_to "/relatorios/REL-0001"
    follow_redirect!
    assert_select "[data-record=REL-0001] [data-snapshot-section]", minimum: 4
    assert_equal [ "Pessoa · #{people(:caio_demo).name}", "owner" ], [ report.document["titulo"], report.events.sole.presence ]

    get "/pessoas/caio-demo"
    press
    assert_redirected_to "/relatorios/REL-0001", "asked again, it is that one"
    assert_equal 1, ExtensionRecord.count
  end

  test "makes the report of the project he chose, wherever Planejamento shows it" do
    turn_on "reports"
    { "/planejamento/PROJ-91" => "PROJ-91", "/planejamento/#{deliverables(:planta).code}" => deliverables(:planta).project.code, "/planejamento/PROJ-91/editar" => "PROJ-91" }.each do |path, code|
      get path
      assert_response :success, path
      assert_equal({ "tipo" => "projeto", "projeto" => code }, asked, path)
    end
    press
    assert_redirected_to "/relatorios/REL-0001"
    assert_equal "Projeto · Reforma da loja", report.document["titulo"]
  end

  test "offers nothing on his own page, nor where no project is chosen" do
    turn_on "reports"
    get "/pessoas/voce"
    assert_response :success
    assert_select "[data-command=page-act]", count: 0

    goal = acting_as(:owner) { Goal.add(title: "Forno novo", reason: "combinado") }
    get "/planejamento", params: { objetivo: goal.code }
    assert_response :success
    assert_select "[data-project-actions], [data-command=page-act]", count: 0
  end

  test "says what is true of a project that is over, of one with nothing, and of a person he only watches" do
    turn_on "reports"
    projects(:reforma).update_columns(status: "finalizado")
    get "/planejamento/PROJ-91"
    press
    follow_redirect!
    assert_select "[data-record=REL-0001] [data-snapshot-section]", text: /Finalizado/i

    empty = projects(:ponto_novo)
    Task.where(project: empty).update_all(project_id: nil)
    empty.plan_deliverables.each { it.update_columns(project_id: projects(:reforma).id) }
    get "/planejamento/PROJ-94"
    press
    follow_redirect!
    assert_select "[data-record=REL-0002] [data-snapshot-section]", text: /Nada nesta seção/, minimum: 2

    Task.where(owner: people(:caio_demo)).update_all(list: "watching")
    get "/pessoas/caio-demo"
    press
    follow_redirect!
    assert_select "[data-record=REL-0003] [data-snapshot-section]:has(h4)", text: /O que me deve\s+Nada nesta seção\.\s+O que eu só acompanho não entra aqui\./
    assert_no_match(/#{Task.where(owner: people(:caio_demo)).pluck(:code).join("|")}/, report("REL-0003").snapshot.to_json, "what he only watches is in no report")
  end

  test "has nothing on either page while the extension is off, was removed or did not load" do
    bring
    assert_equal 1, offered("/pessoas/caio-demo") * offered("/planejamento/PROJ-91")

    turn_off "fichas_demo"
    assert_equal [ 0, 0 ], both
    assert_no_match(/fichas_demo/, response.body)

    turn_on "fichas_demo"
    FileUtils.rm_rf(@packages.join("fichas_demo"))
    read_packages
    assert Extension.find_by!(name: "fichas_demo").enabled, "its switch stays"
    assert_equal [ 0, 0 ], both

    Extension.find_by!(name: "fichas_demo").destroy!
    assert_equal [ 0, 0 ], both
    turn_off "reports"
    assert_equal [ 0, 0 ], both
  end

  test "a press on a page drawn before the extension was turned off goes back to that page, and says so" do
    turn_on "reports"
    bring
    { "/pessoas/caio-demo" => "/pessoas/caio-demo", "/planejamento/PROJ-91" => "/planejamento/PROJ-91" }.each do |path, back|
      { "reports" => "Relatórios", "fichas_demo" => "“Demo fichas_demo”" }.each do |name, title|
        get path
        button = css_select("[data-command=page-act]").find { it.parent["action"].start_with?("/#{name}/") }
        turn_off name
        assert_no_difference(-> { ExtensionRecord.count }) { press(button, from: "https://padaria.example/fora") }
        assert_redirected_to back, "worked out from what was asked, and never the address the request gives"
        assert_equal "A extensão #{title} está desligada, e nada foi feito.", flash[:alert]
        follow_redirect!
        assert_select ".alert", text: /#{title} está desligada/
        turn_on name
      end
    end
  end

  test "any other press of an extension that is off is not found" do
    turn_on "reports"
    get "/pessoas/caio-demo"
    path = act.parent["action"]
    turn_off "reports"
    [ { "tipo" => "pessoa", "pessoa" => "sumiu-demo" }, { "tipo" => "projeto", "projeto" => "PROJ-9999" }, { "tipo" => "semana", "pessoa" => "caio-demo" }, { "tipo" => "pessoa", "pessoa" => { "slug" => "caio-demo" } }, {} ].each do |params|
      post path, params:, headers: { "Accept" => "text/html" }
      assert_response :not_found, params.inspect
    end
    post path, params: { "tipo" => "pessoa", "pessoa" => "caio-demo" }, as: :json
    assert_response :not_found
    assert_no_match "desligada", response.body

    ficha = RECORDS["ficha"]
    week = ficha.merge("prefix" => "SEM", "fields" => ficha["fields"].merge("de" => { "type" => "choice", "required" => true, "options" => %w[ semana ] }), "snapshot" => ficha["snapshot"].merge("of" => ficha["snapshot"]["of"].slice("semana")))
    bring(records: { **RECORDS, "semanal" => week }, commands: { **COMMANDS, "gerar_semanal" => { "act" => "generate", "record" => "semanal" } })
    turn_off "fichas_demo"
    post "/fichas_demo/gerar_semanal", params: { "de" => "semana", "quem" => "caio-demo" }, headers: { "Accept" => "text/html" }
    assert_response :not_found, "a command that no page of the Core's has"
  end

  test "shows a stranger's words as its own, with the extension they are of, and as text" do
    bring(manifest: { "title" => "Fichas <i>y</i>" }, labels: labels_of("fichas_demo", RECORDS).deep_merge("fichas_demo" => { "records" => { "ficha" => { "name" => HOSTILE } } }))
    { "/pessoas/caio-demo" => { "de" => "gente", "quem" => "caio-demo" }, "/planejamento/PROJ-91" => { "de" => "obra", "obra" => "PROJ-91" } }.each do |path, params|
      get path
      assert_equal "Gerar “#{HOSTILE}”, da extensão “Fichas <i>y</i>”", act.text.squish, path
      assert_empty act.css("b, i"), path
      assert_equal params, asked, path
      press
      assert_match %r{/fichas_demo/FIC-000\d\z}, response.location, path
    end
    assert_equal 2, ExtensionRecord.count
  end

  test "gives each extension's a key no other control of the page has, in the order they were turned on" do
    turn_on "reports"
    bring
    turned = Extension.turned_on & %w[ reports fichas_demo ]
    [ "/pessoas/caio-demo", "/planejamento/PROJ-91", "/planejamento/#{deliverables(:planta).code}" ].each do |path|
      get path
      assert_equal turned.zip(%w[ t w ]), css_select("[data-command=page-act]").map { [ it.parent["action"].split("/").second, it["aria-keyshortcuts"] ] }, path
      keys = css_select("[aria-keyshortcuts]").flat_map { it["aria-keyshortcuts"].split }
      assert_empty keys.tally.select { |key, times| Extension::PageActs::KEYS.include?(key) && times > 1 }, path
    end

    stub_const(Extension::PageActs, :KEYS, %w[ t ]) do
      get "/pessoas/caio-demo"
      assert_equal [ "t", nil ], css_select("[data-command=page-act]").map { it["aria-keyshortcuts"] }, "one past the last letter is a button all the same"
    end
  end

  test "makes nothing for a package that says it reads more than he accepted, and tells him so" do
    bring
    write_reading(screens: with_pages, reads: [ *READS, "shifts.read" ])
    read_packages
    get "/pessoas/caio-demo"
    assert_no_difference(-> { ExtensionRecord.count }) { press }
    assert_response :unprocessable_entity
    assert_select "dialog", text: /#{Regexp.escape(I18n.t("extensions.refusals.reads_unaccepted", extension: "fichas_demo"))}/
  end

  private
    def with_pages = { **SCREENS, "pages" => PAGES }

    def bring(**)
      write_reading(screens: with_pages, **)
      read_packages
      acting_as(:owner) { Extension.turn_on("fichas_demo", reads: Extension::Activation.new("fichas_demo").reads) }
    end

    def act = css_select("[data-command=page-act]").sole
    def asked(button = act) = button.parent.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }.except("authenticity_token", "_method")
    def press(button = act, from: request.url) = post(button.parent["action"], params: asked(button), headers: { "Accept" => "text/html", "Referer" => from })
    def offered(path) = get(path).then { assert_response(:success) && css_select("[data-command=page-act]").size }
    def both = [ offered("/planejamento/PROJ-91"), offered("/pessoas/caio-demo") ]
    def report(code = "REL-0001") = ExtensionRecord.find_by!(code:)
end
