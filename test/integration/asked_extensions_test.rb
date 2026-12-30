require "test_helper"
require "support/curious_extension"
require "support/mcp_calls"

# An extension asked for something while Brain answers somebody speaks for itself and writes nothing (issue 464, spec/11 §5.4). From every place
# where the Core asks, one that tries to write a row, and to do an act that is the owner's in person, is refused, and the page is drawn.
class AskedExtensionsTest < ActionDispatch::IntegrationTest
  include CuriousExtension, McpCalls, DiskFixtures, ExportFixtures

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

    %i[ write act ].each do |refused|
      parts.each do |address, still_there|
        Curioso::Hand.lets_out = refused
        get address

        assert_response :success, "#{refused} at #{address}"
        assert_select still_there
        assert_select "[data-extension-unanswered]", text: I18n.t("extension_pages.unanswered", title: "Curioso") unless address == "/"
        assert_equal I18n.locale, :"pt-BR"
      end
    end
    assert_nothing_written
  end

  test "says so inside a block's card when only its template is refused" do
    Curioso::Hand.lets_out = nil
    just_before(Brain::Extensions, :drawing) { |*| Curioso::Hand.lets_out = :write }
    get "/"

    assert_response :success
    assert_select "[data-home-block='curioso.curioso'] [data-extension-unanswered]"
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
      assert_equal [ "HTTP_WAY_REFUSES" ], Phone::Way.new(extension: "curioso", address: "https://balcao.example.com", door: 1).refuses
    end
    assert_asked %w[ way_title way_look way_refuses ]
  ensure
    Phone::Look::Asked.clear
  end

  test "asks it what is in the folder of his Brain 2 as itself" do
    Curioso::Engine.imports = true
    load_curioso(officials: false)

    Dir.mktmpdir do |typed|
      acting_as(:owner) do
        Brain2::Import.look(typed)
        Brain2::Import::Keys.look(typed)
      end
    end
    assert_asked %w[ import_look import_keys ]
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
      caller_voice: { voice: "owner" }, lent_voice: "owner", for_a_phone: true, letting_in: Object.new, recorded_event_ids: [ 1 ] }
    names = Current.defaults.keys - %i[ zone presence actor_kind actor_name ]
    assert_empty names - given.keys, "a new attribute of Current: say here what it lends"

    Current.set(given) do
      Brain::Extensions.asking("curioso") do
        names.excluding(:recorded_event_ids).each { assert_nil Current.public_send(it), it }
        assert_empty Current.recorded_event_ids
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
    # Each extension asked a question while the block runs, in order.
    def names_asked
      names = []
      note = ->(name) { names << name.to_s; just_before(Brain::Extensions, :asking, &note) }
      just_before(Brain::Extensions, :asking, &note)
      yield
      names
    end
end
