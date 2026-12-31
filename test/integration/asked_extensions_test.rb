require "test_helper"
require "support/curious_extension"
require "support/mcp_calls"
require "support/empty_brain"

# An extension asked for something while Brain answers somebody speaks for itself and writes nothing (issue 464, spec/11 §5.4). From every place
# where the Core asks, one that tries to write a row, and to do an act that is the owner's in person, is refused, and the page is drawn.
class AskedExtensionsTest < ActionDispatch::IntegrationTest
  include CuriousExtension, McpCalls, DiskFixtures, ExportFixtures, EmptyBrain

  # Each page of his that asks it, and what it asks on that page.
  PAGES = {
    "/curioso" => %w[ page page_template review ],
    "/curioso/BUN-0001" => %w[ page page_template review ],
    "/planejamento/GOAL-91?aba=curioso" => %w[ tab tab_template review ],
    "/" => %w[ block block_template review ],
    "/configuracoes/curioso" => %w[ panel panel_template review ],
    "/revisao" => %w[ review ],
    "/configuracao/curioso" => %w[ review step_template ],
    "/curioso/edit?code=BUN-0001" => %w[ form page page_template review ],
    "/documentos/ligar/BUN-0001" => %w[ page page_template review ]
  }.freeze

  setup { get dev_session_path }

  PAGES.each do |address, places|
    test "draws #{address} with what it asks refused a write and an act of his" do
      get address

      assert_response :success
      assert_asked places
      places.grep(/_template\z/).each { assert_select "main, body", /#{it}/ }
    end
  end

  test "leaves the page standing where it lets the refusal out, and says so in the part that is the extension's" do
    parts = { "/curioso" => "h1", "/curioso/BUN-0001" => "h1", "/planejamento/GOAL-91?aba=curioso" => "[data-record-tab]", "/" => "main",
      "/configuracoes/curioso" => "[data-settings-panel=curioso]", "/configuracao/curioso" => "main footer" }

    %i[ write act queued record gate ].each do |refused|
      parts.each do |address, still_there|
        Curioso::Hand.lets_out = refused
        get address

        assert_response :success, "#{refused} at #{address}"
        assert_select still_there
        assert_select "[data-extension-unanswered]", text: I18n.t("extension_pages.unanswered", title: "Curioso")
        assert_equal I18n.locale, :"pt-BR"
      end
    end
    assert_nothing_written
  end

  test "says so inside a block's card, when its class is refused and when only its template is" do
    %w[ block block_template ].each do |place|
      lets_out :write, at: place
      get "/"

      assert_response :success
      assert_select "[data-home-block='curioso.curioso'] [data-extension-unanswered]", { count: 1 }, place
    end
  end

  test "draws no template over an answer that was refused, and reports the refusal" do
    lets_out :write, at: "page"
    error = assert_error_reported(Brain::Extensions::Refused) { get "/curioso" }.error

    assert_equal [ :question_wrote, "curioso" ], [ error.reason, error.instance_variable_get(:@values)[:extension] ]
    assert_response :success
    assert_select "[data-extension-unanswered]", count: 1
    assert_select "[data-curioso-page]", count: 0
    assert_not_includes Curioso::Hand.tries.map(&:place), "page_template"
  end

  test "tells no other fault as a change it asked for" do
    [ [ :off, "page_template", Brain::Extensions::Refused ], [ :broken, "page", NoMethodError ], [ :broken, "page_template", NoMethodError ] ].each do |fault, place, error|
      lets_out fault, at: place
      raised = assert_raises(error, ActionView::Template::Error) { get "/curioso" }
      assert_kind_of error, raised.cause || raised, "#{fault} at #{place}"
    end

    # A refusal of another kind, before anything is drawn, is the page of a refusal (Commandable#render_error).
    lets_out :off, at: "page"
    get "/curioso"
    assert_equal [ 422, Rails.public_path.join("422.html").read ], [ response.status, response.body ]
  end

  test "says in Revisão, in Início and to an agent that what waits could not be read, whatever the fault" do
    empty_the_brain
    load_curioso
    %i[ write broken ].each do |fault|
      lets_out fault, at: "review"
      line = I18n.t("reviews.unread", kind: "Curioso", extension: "Curioso")

      get "/revisao"
      assert_select "[data-review-unread=curioso]", text: line
      assert_select "[data-reviews-empty]", count: 0
      assert_select "[data-reviews-none]", count: 0
      assert_select "[data-review-filter=curioso]", text: /Curioso\s+não lido/

      get "/revisao?tipo=perguntas"
      assert_select "[data-review-unread=curioso]"
      assert_select "[data-reviews-none]"

      get "/revisao?tipo=curioso"
      assert_select "[data-reviews-none]", count: 0

      get "/"
      assert_select "[data-needs] [data-review-unread=curioso]", text: line
      assert_select "[data-needs-empty]", count: 0

      acting_as(:owner) { assert_equal [ 0, %w[ curioso ] ], ReviewQueue.new.then { [ it.total, it.unread.map(&:key) ] } }
    end

    Curioso::Hand.clear
    get "/revisao"
    assert_select "[data-review-unread]", count: 0
  end

  test "comes back with only what he typed when a refused save cannot read the record" do
    lets_out :write, at: "form"
    post "/curioso/edit", params: { code: "BUN-0001", title: "Pão queimado" }

    assert_response :unprocessable_entity
    assert_select "#form-dialog [data-form-only-typed]", text: I18n.t("extension_pages.only_typed", title: "Curioso")
    assert_select "#form-dialog [name=title]" do |(field)|
      assert_equal "Pão queimado", field["value"]
    end
    assert_select "#form-dialog [name=code][value='BUN-0001']"
    assert_select "#form-dialog [name=note]", count: 0

    Curioso::Hand.clear
    post "/curioso/edit", params: { code: "BUN-0001", title: "Pão queimado" }
    assert_select "#form-dialog [data-form-only-typed]", count: 0
    assert_select "#form-dialog [name=note][value='Sem glúten']"
  end

  test "shows a record in ⌘K by its code when its title was refused, and none that is not there" do
    lets_out :write, at: "record"
    acting_as(:owner) do
      found = assert_error_reported(Brain::Extensions::Refused) { @found = JumpMenu.new("BUN-0001").results.first } && @found
      assert_equal [ "BUN-0001", "", "/curioso/BUN-0001" ], [ found.code, found.title, found.path ]
      assert_not_includes JumpMenu.new("BUN-0009").results.map(&:code), "BUN-0009"
    end
    get "/ir-para?q=BUN-0001"
    assert_response :success
    assert_includes response.body, "BUN-0001"
  end

  test "loads another extension's records inside the question" do
    Curioso::Hand.as_loaded = true
    acting_as(:owner) do
      Brain::Extensions.find_records([ BUN ])
      Brain::Extensions.histories([ BUN ])
      Brain::Extensions.records("curioso.bun")
    end

    assert_operator Curioso::Hand.tries.count { it.place == "loaded" }, :>=, 3
    assert_asked %w[ loaded record ]
  end

  test "names the extension whose question it was, when one is asked inside another's" do
    error = assert_raises(Brain::Extensions::Refused) do
      Brain::Extensions.asking("processes") { Brain::Extensions.asking("curioso") { Area.insert({ slug: "curioso-x", name: "x" }) } }
    end

    assert_match(/curioso/, error.message)
  end

  test "opens the page, with why, in place of a form whose values were refused" do
    Curioso::Hand.lets_out = :act
    get "/curioso/edit?code=BUN-0001"
    assert_redirected_to "/curioso/BUN-0001"

    Curioso::Hand.lets_out = nil
    follow_redirect!
    assert_includes response.body, I18n.t("extension_pages.unanswered", title: "Curioso")
  end

  test "asks it for Saúde, ⌘K and another extension's reading as itself" do
    acting_as(:owner) do
      assert_equal "health", Health::Checks.extensions.find { it.check == "curioso.curioso" }.cause
      assert_asked %w[ health ]

      assert_equal "Pão de queijo", JumpMenu.new("BUN-0001").results.first.title
      assert_equal "Pão de queijo", Brain::Extensions.find_record(BUN)["title"]
      assert_equal [ BUN ], Brain::Extensions.records("curioso.bun").pluck("code")
      assert_asked %w[ record ], times: 3

      event = Event.create!(eventable: Curioso::Bun.sole, action: "v2_bun_baked", particulars: {}, presence: "owner", actor_kind: "owner", occurred_on: Current.today, prov: "doc", source: "x")
      assert_equal [ [ "bun_baked" ] ], Brain::Extensions.histories([ BUN ]).values.map { |told| told.map(&:action) }, event.inspect
      assert_asked %w[ retell ]
    end
  end

  test "asks it for an export's text as itself, and the export is his" do
    export = acting_as(:owner) { Export.write(kind: "curioso") }

    assert_equal "export", folder.join("brain-curioso.md").read
    assert_equal "owner", export.events.sole.actor_kind
    assert_asked %w[ export ]
  end

  test "asks it for the text of a resource as itself, whatever token reads it" do
    token = mcp_token(:relay)
    mcp_initialize(token:)
    mcp_rpc("resources/read", { uri: "brain://curioso" }, token:)

    assert_includes response.body, "resource"
    assert_asked %w[ resource ]
  end

  test "asks it how a phone's way stands as itself" do
    Phone::Look::Asked.clear
    acting_as(:owner) do
      assert_equal "way_title", Phone::Look.title_of("curioso")
      assert_equal "way_look", Phone::Look.of("curioso").said
      Current.set(opening_program: "curioso") { Phone::Way.open_program("curioso") }
      assert_equal [ "HTTP_WAY_REFUSES" ], Phone::Way.new(extension: "curioso", address: "https://balcao.example.com", door: 1).refuses
    end
    assert_asked %w[ way_title way_look way_refuses way_open_program ]
  ensure
    Phone::Look::Asked.clear
  end

  test "asks it what is in the folder of his Brain 2 as itself" do
    Curioso::Engine.imports = true
    load_curioso(officials: false)

    Dir.mktmpdir do |typed|
      acting_as(:owner) do
        Brain2::Import.look(typed)
        MemorySetup.current.update_columns(mode: "off") if MemorySetup.current.persisted?
        assert_equal [ "import_key_values" ], Brain2::Import::Keys.look(typed).choices.values.pluck("key")
        assert_equal [ "import_running" ], Brain2::Switch.running(typed, computer: Struct.new(:reading).new({}))["services"]
      end
    end
    assert_asked %w[ import_look import_keys import_key_values import_running ]
  end

  test "reads the portfolio for an agent as the extension whose tool it is" do
    turn_on "opportunities", "processes"
    token = mcp_token(:relay)
    mcp_initialize(token:)

    { "opportunities" => "opportunities", "portfolio_overview" => "opportunities", "process" => "processes" }.each do |tool, extension|
      asked = names_asked { mcp_call(tool, tool == "process" ? { "id" => "PROC-0001" } : {}, token:) }
      assert_equal extension, asked.first, tool
    end
  end

  test "asks the memory's server which version it is as itself" do
    turn_on "hindsight"
    stub_request(:any, %r{\Ahttp://127\.0\.0\.1:8890/}).to_rack(FakeHindsight.new)
    voice = nil
    just_before(Hindsight::Provider, :version) { voice = [ Current.voice, Current.acting_extension ] }
    get settings_memory_server_path

    assert_response :success
    assert_equal %w[ extension hindsight ], voice
  end

  test "is asked with nothing of the request, whoever makes it" do
    given = { presence: "agent", quote: "pode fechar", via: "mcp", device: Object.new, scopes: %w[ read relay ], run: Object.new, undoing: Object.new, command: "x.y",
      caller_voice: { voice: "owner" }, lent_voice: "owner", for_a_phone: true, letting_in: Object.new, limit: Object.new, unheard: "pode", refused_yeses: [ {} ], recorded_event_ids: [ 1 ], opening_program: "curioso" }
    names = Current.defaults.keys - %i[ zone presence actor_kind actor_name ]
    assert_empty names - given.keys, "a new attribute of Current: say here what it lends"

    Current.set(given) do
      Brain::Extensions.asking("curioso") do
        names.excluding(:recorded_event_ids, :refused_yeses).each { assert_nil Current.public_send(it), it }
        assert_empty Current.recorded_event_ids + Current.refused_yeses
        assert_equal [ "system", "extension", "curioso" ], [ Current.presence, Current.voice, Current.acting_extension ]
      end
      given.each { |name, value| assert_equal value, Current.public_send(name) }
    end
    Current.set(presence: "unattended") { Brain::Extensions.asking("curioso") { assert_equal "unattended", Current.voice } }
  end

  test "speaks for itself inside another extension's question, and gives it back" do
    Brain::Extensions.asking("processes") do
      Brain::Extensions.asking("curioso") { assert_equal "curioso", Current.acting_extension }
      assert_equal "processes", Current.acting_extension
    end
    assert_raises(ArgumentError) { Brain::Extensions.asking("Curioso!") { flunk } }
  end

  test "runs no command that writes from inside a question" do
    code = Processes::Process.first&.code || acting_as(:owner) { Processes::Process.add(title: "Fornada da manhã", area: areas(:producao).slug).code }
    retire = ExtensionCommand.all.find { it.name == "processes.retire" }
    turn_on "processes"

    error = assert_raises(Brain::Error) { Brain::Extensions.asking("processes") { retire.call({ "code" => code, "reason" => "teste" }) } }
    assert_kind_of Brain::Error, error
    assert_raises(Brain::Error::ForbiddenPresence) do
      acting_as(:owner) { ActiveRecord::Base.while_preventing_writes { retire.call({ "code" => code, "reason" => "teste" }) } }
    end
    assert_equal "ativo", Processes::Process.find_by!(code:).status
  end

  test "still undoes an extension's event as the owner, whose act it is" do
    process = acting_as(:owner) { Processes::Process.add(title: "Fornada da noite", area: areas(:producao).slug) }
    acting_as(:owner) { process.retire(reason: "acabou") }
    undone = acting_as(:owner) { process.events.order(:id).last.undo }

    assert_equal [ [ "owner", "owner" ] ], undone.map { [ it.presence, it.actor_kind ] }
    assert_equal "ativo", process.reload.status
  end

  private
    def lets_out(fault, at:) = (Curioso::Hand.lets_out, Curioso::Hand.lets_out_at = fault, at)

    # Each extension asked a question while the block runs, in order.
    def names_asked
      names = []
      note = ->(name) { names << name.to_s; just_before(Brain::Extensions, :asking, &note) }
      just_before(Brain::Extensions, :asking, &note)
      yield
      names
    end
end
