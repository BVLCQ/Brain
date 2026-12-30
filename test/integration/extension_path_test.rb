require "test_helper"
require "support/mcp_calls"
require "support/draft_fixtures"
require "support/export_fixtures"
require "brain/cli/extension_kit"

# The whole path of an extension (P7-07, N-03, N-04; spec/11 §5 to §10), as the phase's report ran it by hand: his agent writes one with the kit, he
# installs it here, it goes to the catalog, and another Brain takes it from the store, updates it and removes it. The package is the one that run
# wrote (test/fixtures/files/packages/assadeiras: its first version, and the files the second one changes). Nothing leaves: the catalog and
# the author's repository are the tests' own (StoreFixtures), and what GitHub does between them is brain-extensions' to test.
class ExtensionPathTest < ActionDispatch::IntegrationTest
  include DraftFixtures, ExportFixtures, McpCalls

  NAME = "assadeiras"
  VERSIONS = Rails.root.join("test/fixtures/files/packages", NAME)
  LIST_PAGE = "/configuracoes/extensoes"
  STORE = "#{LIST_PAGE}/loja"
  OFFERS = "#{LIST_PAGE}/de-fora"

  test "goes from the kit to a Brain, to the catalog, and to another Brain that installs, updates and removes it" do
    written, today = nil, Current.today
    loan = { cafe: "Café de caio-demo", quantidade: 12, saida: today - 10, volta: today - 1, preco: "45.00" }

    a_brain do
      kit = Brain::Cli::ExtensionKit.new(base: @repositories.to_s)
      draft = kit.new_package(NAME, inside: drafts.tap { it.mkpath(mode: 0o700) }.to_s)
      write_version("1.0.0", draft)
      written = kit.validate(draft)
      assert_equal [ NAME, "1.0.0" ], written.values_at("name", "version")

      get "#{LIST_PAGE}/criar?rascunho=#{NAME}"
      assert_select "[data-draft-reading=ok]", text: /“Assadeiras emprestadas” v1\.0\.0/
      post OFFERS, params: { rascunho: NAME }
      follow_redirect!
      press_dialog
      assert_equal "“Assadeiras emprestadas” instalada e ligada.", flash[:notice]
      assert_equal [ written["digest"], true ], installed.then { [ it.content_digest, it.enabled ] }

      code = command("emprestar", **loan)["code"]
      assert_equal "ASSA-0001", code
      command("dar_baixa", code:)
      assert_equal "devolvido", state(code)
      undo(Event.where(code:).last)
      assert_equal "no_cafe", state(code)
      post "/exportacoes.json", params: { export: { kind: "assadeiras_lista" } }, as: :json
      assert_response :created
      assert_match "| Café de caio-demo | 12 |", folder.glob("*.md").sole.read
    end

    a_brain do
      entry = publish("1.0.0")
      assert_equal written["digest"], entry["digest"], "the catalog admits what the kit judged"
      assert_equal [ false, 0 ], [ Extension.exists?(name: NAME), ExtensionRecord.count ], "another Brain, which never had it"

      post "#{STORE}/leitura"
      assert_equal "Catálogo lido: 1 extensão.", flash[:notice]
      get "#{LIST_PAGE}/#{NAME}/instalar/confirmar"
      press_dialog
      assert_equal "“Assadeiras emprestadas” instalada e ligada.", flash[:notice]
      assert_equal [ "catalog", "1.0.0", entry["sha"], entry["digest"] ], pinned
      code = command("emprestar", **loan)["code"]
      command("dar_baixa", code:)
      assert_equal "10", command("abrir", code:).dig("computed", "dias_fora"), "the first version counts on after the trays are back"

      newer = publish("1.1.0")
      assert_not_equal entry["sha"], newer["sha"]
      post "#{STORE}/leitura"
      assert_equal [ "catalog", "1.0.0", entry["sha"], entry["digest"] ], pinned, "reading the catalog updates nothing"
      post OFFERS, params: { newer: NAME }
      follow_redirect!
      assert_select "dialog h2", text: "Atualizar “Assadeiras emprestadas” · v1.0.0 → v1.1.0"
      press_dialog
      assert_equal [ "catalog", "1.1.0", newer["sha"], newer["digest"] ], pinned
      assert installed.enabled
      assert_equal [ "devolvido", "0" ], [ state(code), command("abrir", code:).dig("computed", "dias_fora") ]

      get "#{LIST_PAGE}/#{NAME}/remover/confirmar"
      assert_select "[data-removal-records]", text: /Guarda 1 registro/
      press_dialog(export_records: "1")
      assert_not Extension.exists?(name: NAME)
      assert_not @packages.join(NAME).exist?
      assert_equal code, ExtensionRecord.sole.code
      assert_match "Café de caio-demo", folder.join("brain-records-#{NAME}.md").read
      get "/#{NAME}"
      assert_response :not_found
    end
  end

  # P7-04b: whoever wrote it, and the owner, read the same sentence wherever the package stops.
  test "says a mistake in the same words in the kit, on the draft's page, as it is installed from a folder and in Saúde" do
    says = "No arquivo “records.yml”, em “emprestimo.fields.quantidade.type”: “number” não vale aqui. Cabe um destes: text, integer, money, boolean, date, choice, link, person."

    a_brain do
      wrong = write_version("1.0.0", drafts.join(NAME).tap(&:mkpath))
      drafts.chmod(0o700)
      wrong.join("records.yml").then { it.write(it.read.sub("quantidade: { type: integer", "quantidade: { type: number")) }

      kit = Brain::Cli::ExtensionKit.new(base: @repositories.to_s)
      assert_equal says, assert_raises(Brain::Cli::Failure) { kit.validate(wrong.to_s) }.message
      get "#{LIST_PAGE}/criar?rascunho=#{NAME}"
      assert_select "[data-draft-refusal]", text: says
      post OFFERS, params: { extension_source: wrong.to_s }
      follow_redirect! if response.redirect?
      assert_select "[data-offer-refusal]", text: says

      FileUtils.cp_r(wrong, @packages)
      with_packages { get "/configuracoes/saude" }
      assert_select "article[data-check='#{NAME}.package'] p", text: says
    end
  end

  private
    # A Brain with the demo and nothing installed. What it writes is taken back at the end, its rows and its packages, so that the next one is another.
    def a_brain
      ActiveRecord::Base.transaction(joinable: false, requires_new: true) do
        reset!
        get dev_session_path
        with_drafts { yield }
        raise ActiveRecord::Rollback
      end
    ensure
      FileUtils.rm_rf(@packages.children)
    end

    # The files of a version over what is there: the second one is the first with its own on top.
    def write_version(version, into)
      FileUtils.cp_r("#{VERSIONS.join(version)}/.", into)
      Pathname(into)
    end

    def publish(version)
      admit(NAME, repo: "https://github.com/heitor-demo/extensoes", subdir: NAME) do
        folder = @packages.join(NAME).tap(&:mkpath)
        [ "1.0.0", version ].uniq.each { write_version(it, folder) }
        folder
      end
    end

    def press_dialog(**more)
      form = css_select("dialog form[method=post]").first || raise([ response.status, flash.to_h, css_select("dialog").text.squish, css_select("dialog").to_s[0, 1500] ].inspect)
      post form["action"], params: { **form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }, **more }
    end

    def command(name, **params)
      name == "abrir" ? get("/#{NAME}/#{name}.json", params:) : post("/#{NAME}/#{name}.json", params:, as: :json)
      assert_response :success, response.body
      response.parsed_body.fetch("data")
    end

    def installed = Extension.find_by!(name: NAME)
    def pinned = installed.then { [ it.source, it.version, it.pinned_commit, it.content_digest ] }
    def state(code) = ExtensionRecord.find_by!(code:).state
end
