require "test_helper"

# Brain 2's read tools over /mcp (F-05, spec/03 §5 and §7, P4-04): each answers Brain 2's output shape on the demo
# fixtures, over the query objects the pages are built from; an unknown record is `not_found` ("não consta"), a name
# several people answer to is `ambiguous`, an unknown or mistyped param is `usage`, and a token without `read` is
# refused whatever its presence. A read never writes, and the text it answers is escaped for a terminal. The outputs
# are held to Brain 2's own on its demo by test/import/read_tools_oracle_test.rb.
class McpReadToolsTest < ActionDispatch::IntegrationTest
  include McpCalls, MachineZone, PdfReading, TaskTestHelper

  setup do
    BrainMcp::Endpoint.reset!
  end

  test "answers brain_overview with Brain 2's shape: today, its fourteen counts, the goals, the week's agenda and the open proposals" do
    body, error = mcp_call("brain_overview", {}, token: mcp_token(:read))

    assert_not error
    assert_equal %w[ today counts goals agenda_7d proposals focus ], body.keys
    assert_equal "2026-12-14", body["today"]
    assert_equal Counts::KEYS.map(&:to_s), body["counts"].keys
    assert_equal({ "mine_open" => 3, "mine_overdue" => 1, "waiting_open" => 1, "outbox_pending" => 0, "feedback_pending" => 0 }, body["counts"].slice("mine_open", "mine_overdue", "waiting_open", "outbox_pending", "feedback_pending"))
    assert_equal %w[ GOAL-91 GOAL-92 GOAL-93 ], body["goals"].map { it["id"] }
    goal = body["goals"].first
    assert_equal %w[ id title status progress health_label declared projects ], goal.keys
    assert_equal %w[ done total weight_done weight_total pct ], goal["progress"].keys, "Brain 2's progress carries its percentage"
    assert_equal %w[ id title progress health next_due ], goal["projects"].first.keys
    assert_equal %w[ level label reason ], goal["projects"].first["health"].keys
    assert_equal "PROJ-91", goal["projects"].first["id"]
    assert_equal({ "id" => "PROP-0901", "kind" => "reestimar", "summary" => "Encomendar o forno novo leva 2h com a visita do fornecedor", "target" => "TASK-0902",
      "into" => nil, "evidence" => "Na reunião da obra de 10/12, o fornecedor pediu uma visita antes do pedido", "date" => proposals(:reestimar_forno_novo).proposed_on.to_s,
      "issue_title" => nil, "issue_body" => nil },
      body["proposals"].first)
    assert_nil body["focus"], "no focus plan is built in Brain yet"
    assert_equal %w[ date kind id title project overdue_days status ], body["agenda_7d"].first.keys
    assert_equal 2, body["agenda_7d"].find { it["id"] == "TASK-0908" }["overdue_days"], "the late ones are in the week, with their lateness"
    assert_equal 0, body["agenda_7d"].find { it["id"] == "TASK-0901" }["overdue_days"]
  end

  test "answers brain_actions with Brain 2's action dict, the open ones by default, without the history" do
    body, = mcp_call("brain_actions", {}, token: mcp_token(:read))

    assert_equal %w[ TASK-0901 TASK-0902 TASK-0903 TASK-0904 TASK-0905 TASK-0908 ], body.map { it["id"] }
    forno = body.first
    assert_equal %w[ id title owner owner_name list status kanban open mine due due_in due_suggested due_reason overdue_days aging_days effort_min priority
      parked project project_title goal deliverable blocked_by blocked_by_all unblocks people link origin source source_label prov opened closed how outcome
      files ], forno.keys
    assert_equal({ "id" => "TASK-0901", "title" => "Conferir o forno a lenha", "owner" => "voce", "owner_name" => "Você (demo)", "list" => "mine", "status" => "aberta",
      "kanban" => "a fazer", "open" => true, "mine" => true, "due" => "2026-12-18", "due_in" => 4, "due_suggested" => false, "overdue_days" => 0, "effort_min" => 90,
      "priority" => "alta", "parked" => false, "project" => nil, "goal" => nil, "blocked_by" => [], "people" => [], "source" => "painel",
      "source_label" => "painel", "prov" => "declarado", "opened" => "2026-12-01", "closed" => nil, "how" => nil, "outcome" => nil, "files" => [] }, forno.slice(*forno.keys - %w[ due_reason aging_days blocked_by_all unblocks link origin project_title deliverable ]))
    assert_equal "painel", forno["source_label"], "a source that is no original reads as its own name"
    assert_equal [], ids_of("brain_actions", { owner: "ninguem" }), "an owner nobody is matches nothing, never the unowned tasks"
    orcamento = body.find { it["id"] == "TASK-0903" }
    assert_equal "SRC-0001", orcamento["source_label"], "a code Brain does not hold reads as it came"
    assert_equal [], orcamento["files"]
    assert_equal 4, orcamento["aging_days"], "Monday 14 December, four days after it opened"
    assert_equal({ "overdue_days" => 0, "due_in" => 2, "owner_name" => "Caio-demo", "project" => "PROJ-91", "project_title" => "Reforma da loja", "goal" => "GOAL-91" },
      orcamento.slice("overdue_days", "due_in", "owner_name", "project", "project_title", "goal"))

    acting_as(:owner) { Task.open(title: "Ligar para o marceneiro", source: "SRC-0901", prov: "declarado") }
    body, = mcp_call("brain_actions", { owner: "voce" }, token: mcp_token(:read))
    ligar = body.find { it["title"] == "Ligar para o marceneiro" }
    assert_equal "Reunião da obra (10/12)", ligar["source_label"], "an original Brain holds reads as its document's title and day"
    assert_equal [ "SRC-0901" ], ligar["files"].map { it["id"] }, "the source's document travels with the task"
    assert_equal "Reunião da obra", ligar["files"].first["name"]

    body, = mcp_call("brain_actions", { include_closed: true }, token: mcp_token(:read))
    assert_equal %w[ TASK-0001 TASK-0901 TASK-0902 TASK-0903 TASK-0904 TASK-0905 TASK-0906 TASK-0907 TASK-0908 ], body.map { it["id"] }, "in code order, the task made above among them"
    assert_equal [ "fechada", "feita" ], body.find { it["id"] == "TASK-0906" }.values_at("status", "kanban")
    assert_equal({ "list" => "waiting", "owner" => "caio-demo" }, body.find { it["id"] == "TASK-0903" }.slice("list", "owner"))
  end

  test "filters brain_actions by list, project in any form of its code and owner, and answers nothing for a project that is not" do
    assert_equal %w[ TASK-0903 ], ids_of("brain_actions", { list: "waiting" })
    assert_equal %w[ TASK-0902 TASK-0903 ], ids_of("brain_actions", { project: "PROJ-91" })
    assert_equal %w[ TASK-0902 TASK-0903 ], ids_of("brain_actions", { project: "p91" }), "Brain 2's old forms of a code still name the project"
    assert_equal %w[ TASK-0903 ], ids_of("brain_actions", { owner: "caio-demo" })
    assert_equal [], ids_of("brain_actions", { project: "PROJ-99" })
    assert_equal [], ids_of("brain_actions", { list: "waiting", owner: "voce" })
  end

  test "answers brain_decisions as Brain 2's rows, filtered by project, decider and earliest date" do
    body, = mcp_call("brain_decisions", {}, token: mcp_token(:read))
    assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], body.map { it["id"] }, "the newest first"
    assert_equal %w[ id title date decided_by decided_by_names project project_title goal context rationale status supersedes superseded_by supersede_reason
      source prov ], body.first.keys
    assert_equal %w[ voce caio-demo ], body.find { it["id"] == "DEC-0902" }["decided_by"]

    assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], ids_of("brain_decisions", { person: "voce" })
    assert_equal %w[ DEC-0902 ], ids_of("brain_decisions", { person: "caio-demo" })
    assert_equal %w[ DEC-0901 ], ids_of("brain_decisions", { person: "marina-demo" })
    assert_equal %w[ DEC-0903 ], ids_of("brain_decisions", { person: "heitor-demo", since: "2026-12-01" })
    assert_equal [], ids_of("brain_decisions", { project: "" }), "a project nothing is named by matches nothing, as Brain 2's exact compare did"
    assert_equal %w[ DEC-0902 DEC-0903 ], ids_of("brain_decisions", { since: "2026-12-01" })
    assert_equal [], ids_of("brain_decisions", { project: "PROJ-91" }), "no fixture decision sits in a project"
    acting_as(:owner) { Decision.make(title: "Trocar a bancada", decided_by: "eu", project: "P91", prov: "declarado", occurred_on: Date.new(2026, 12, 12)) }
    assert_equal [ "DEC-0001" ], ids_of("brain_decisions", { project: "PROJ-91" })
    assert_equal [ "DEC-0001" ], ids_of("brain_decisions", { project: "P91" }), "any form of the code"
    assert_equal [], ids_of("brain_decisions", { project: "G91" }), "a goal's code is no project: nothing matches"
  end

  test "answers brain_project with the project's page, its decisions and its tasks by list answered whole" do
    body, = mcp_call("brain_project", { id: "P91" }, token: mcp_token(:read))

    assert_equal %w[ actions decisions deliverables goal goal_title health id next_due people progress status timeline title ], body.keys.sort
    assert_equal({ "id" => "PROJ-91", "title" => "Reforma da loja", "goal" => "GOAL-91", "goal_title" => "Primeiro ponto sem sustos", "status" => "ativo" }, body.slice("id", "title", "goal", "goal_title", "status"))
    assert_equal %w[ level label reason ], body["health"].keys
    assert_equal %w[ done total weight_done weight_total pct ], body["progress"].keys
    assert_equal %w[ mine waiting watching closed ], body["actions"].keys
    assert_equal %w[ TASK-0902 ], body["actions"]["mine"].map { it["id"] }
    assert_equal "PROJ-91.3", body["actions"]["mine"].first["deliverable"]
    assert_equal %w[ PROJ-91.1 PROJ-91.2 PROJ-91.3 PROJ-91.4 ], body["deliverables"].map { it["id"] }
    assert_equal %w[ id title owner owner_name list status kanban open mine due due_in due_suggested due_reason overdue_days aging_days effort_min priority
      parked project project_title goal deliverable blocked_by blocked_by_all unblocks people link origin source source_label prov opened closed how outcome
      history files ], body["actions"]["mine"].first.keys
    assert_equal [], body["decisions"]
  end

  test "refuses a record that is not there with não consta, as a tool error" do
    body, error = mcp_call("brain_project", { id: "PROJ-99" }, token: mcp_token(:read))

    assert error
    assert_equal({ "ok" => false, "error" => { "code" => "not_found", "message" => "projeto PROJ-99 não consta" } }, body)
  end

  test "answers brain_project with its own decisions, the newest first, the superseded one too" do
    acting_as(:owner) do
      Decision.make(title: "Trocar a bancada", decided_by: "eu", project: "P91", prov: "declarado", occurred_on: Date.new(2026, 12, 11))
      Decision.make(title: "Manter a bancada", decided_by: "eu", project: "P91", prov: "declarado", occurred_on: Date.new(2026, 12, 12), supersedes: "DEC-0001")
      Decision.make(title: "Assar panetone", decided_by: "eu", project: "P92", prov: "declarado", occurred_on: Date.new(2026, 12, 12))
    end
    body, = mcp_call("brain_project", { id: "P91" }, token: mcp_token(:read))

    assert_equal [ [ "DEC-0002", nil ], [ "DEC-0001", "DEC-0002" ] ], body["decisions"].map { it.values_at("id", "superseded_by") }
  end

  test "answers brain_person as Pessoas' row for a name, an alias or an e-mail, and refuses a name nobody or several people answer to" do
    body, = mcp_call("brain_person", { name: "marina-demo@example.com" }, token: mcp_token(:read))
    assert_equal "marina-demo", body["id"]
    assert_equal %w[ id name aliases role relation email is_owner last_interaction owes_me i_owe decisions artifacts projects mentions ], body.keys
    assert body["owes_me"].is_a?(Array) && body["decisions"].is_a?(Array)

    body, = mcp_call("brain_person", { name: "@Sonia" }, token: mcp_token(:read))
    assert_equal "sonia-demo", body["id"], "a word of the name, with Brain 2's @, resolves"

    body, error = mcp_call("brain_person", { name: "ninguém" }, token: mcp_token(:read))
    assert error
    assert_equal "not_found", body.dig("error", "code")

    acting_as(:owner) { Person.add(name: "Marina-silva", slug: "marina-silva") }
    body, error = mcp_call("brain_person", { name: "marina" }, token: mcp_token(:read))
    assert error
    assert_equal "ambiguous", body.dig("error", "code")
    assert_equal %w[ marina-demo marina-silva ], body.dig("error", "candidates")
  end

  test "answers brain_timeline with what happened and what is due inside the window asked" do
    body, = mcp_call("brain_timeline", {}, token: mcp_token(:read))

    assert_equal %w[ past future ], body.keys
    assert_equal %w[ date kind id title project who people ], body["past"].first.keys
    assert_equal %w[ date kind id title project overdue ], body["future"].first.keys
    assert body["past"].map { it["id"] }.include?("WIN-0902")
    assert_equal %w[ TASK-0905 TASK-0908 PROJ-92.2 PROJ-91.3 TASK-0901 PROJ-93.1 ], body["future"].map { it["id"] }, "the late ones first, a parked task too"

    body, = mcp_call("brain_timeline", { days_back: 0, days_ahead: 0 }, token: mcp_token(:read))
    assert_equal [], body["past"], "nothing happened today in the fixtures"
    assert_equal %w[ TASK-0905 TASK-0908 PROJ-92.2 ], body["future"].map { it["id"] }, "the future has no lower bound: what is late stays, overdue"
    body, = mcp_call("brain_timeline", { days_back: 2 }, token: mcp_token(:read))
    assert_equal %w[ WIN-0902 ], body["past"].map { it["id"] }, "only what happened since the twelfth"
  end

  test "bounds the timeline's days to the window the timeline answers, and the help says so" do
    assert_usage({ days_back: Timeline::BACK_DAYS + 1 }, "brain_timeline", "param_above", "days_back", max: Timeline::BACK_DAYS)
    assert_usage({ days_ahead: Timeline::AHEAD_DAYS + 1 }, "brain_timeline", "param_above", "days_ahead", max: Timeline::AHEAD_DAYS)
    body, error = mcp_call("brain_timeline", { days_back: Timeline::BACK_DAYS, days_ahead: Timeline::AHEAD_DAYS }, token: mcp_token(:read))

    assert_not error, "the window's edge itself answers"

    { "days_back" => Timeline::BACK_DAYS, "days_ahead" => Timeline::AHEAD_DAYS }.each do |param, bound|
      help = I18n.t("mcp.read_tools.params.#{param}")
      assert_includes help, "(0 a #{bound}", help
      assert_includes help, "limitado à janela da linha do tempo", help
    end
  end

  test "answers brain_wins with the weeks asked, the month's counts and the newest twenty deliveries" do
    body, = mcp_call("brain_wins", { weeks: 2 }, token: mcp_token(:read))

    assert_equal %w[ weeks last_30d deliveries ], body.keys
    assert_equal %w[ 2026-W51 2026-W50 ], body["weeks"].map { it["key"] }, "the newest first, as many as asked"
    assert_equal %w[ key label deliveries deliverables closed decisions ], body["weeks"].first.keys
    assert_equal %w[ WIN-0902 WIN-0901 ], body["weeks"].second["deliveries"], "both delivered in the week before"
    assert_equal 4, body["last_30d"], "the two wins and the two deliverables done these thirty days"
    assert_equal %w[ WIN-0902 WIN-0901 ], body["deliveries"].map { it["id"] }
    assert_equal %w[ id title date ref project project_title result evidence impact prov source source_label files ], body["deliveries"].first.keys
    assert_equal "resultado não declarado", body["deliveries"].first["result"], "Brain 2's words for a win with no result"
    assert_equal "SRC-0001", body["deliveries"].first["source_label"], "a code Brain does not hold reads as it came"

    body, = mcp_call("brain_wins", {}, token: mcp_token(:read))
    assert_equal 4, body["weeks"].size, "Brain 2's default"
  end

  test "answers brain_search with Brain 2's hits, marks a partial match, and says não consta when nothing is found" do
    [ Person, Task, Decision, Win, Original, Artifact ].each { it.find_each(&:reindex) }
    body, = mcp_call("brain_search", { query: "forno" }, token: mcp_token(:read))

    assert body.any? { it["id"] == "TASK-0901" && it["kind"] == "ação" && it["title"] == "Conferir o forno a lenha" }
    hit = body.first
    assert_equal %w[ kind id title date path score ], hit.keys
    assert_nil hit["path"], "Brain has no vault: an artifact is named by its original's code"
    assert_kind_of Numeric, hit["score"]
    assert body.map { it["score"] }.each_cons(2).all? { |a, b| a >= b }, "the best first, as Brain 2 ranked"
    assert body.any? { it["id"] == "DEC-0901" && it["kind"] == "decisão" }
    assert_equal "2026-12-18", body.find { it["id"] == "TASK-0901" }["date"], "an action's date is its due date"

    body, = mcp_call("brain_search", { query: "forno inexistente" }, token: mcp_token(:read))
    assert body.all? { it["match"] == "parcial" }, "one term found nothing: any term does, marked"

    body, = mcp_call("brain_search", { query: "zzzz" }, token: mcp_token(:read))
    assert_equal({ "resultado" => "não consta" }, body)

    body, = mcp_call("brain_search", { query: "forno", limit: 1 }, token: mcp_token(:read))
    assert_equal 1, body.size
  end

  test "reads a document's text by its code, by its file's name and by the path Brain 2 kept it at" do
    body, = mcp_call("brain_read", { path: "SRC-0901" }, token: mcp_token(:read))
    assert_equal "SRC-0901", body["path"]
    assert_equal false, body["truncated"]
    assert_includes body["text"], "Reunião da obra"

    body, = mcp_call("brain_read", { path: "reuniao-da-obra.md" }, token: mcp_token(:read))
    assert_equal "reuniao-da-obra.md", body["path"]
    assert_includes body["text"], "Reunião da obra"

    original = acting_as(:owner) do
      Original.capture(io: StringIO.new("A nota da encomenda.#{'x' * 70_000}"), filename: "encomenda.txt", kind: "documents",
        captured_at: Time.zone.parse("2026-12-10 09:00"), source: "RAW/2026/12/10/notas/encomenda.txt")
    end
    body, = mcp_call("brain_read", { path: "vault/RAW/2026/12/10/notas/encomenda.txt" }, token: mcp_token(:read))
    assert_equal "RAW/2026/12/10/notas/encomenda.txt", body["path"], "Brain 2's vault/ prefix goes"
    assert_equal true, body["truncated"]
    assert_equal 60_000, body["text"].length
    assert_includes body["text"], "A nota da encomenda"
    assert_equal "", Original.find(original.id).extracted_text.to_s, "nothing was written back to the original"
  end

  test "refuses a bare file name two originals share, naming the codes" do
    codes = acting_as(:owner) do
      [ "2026-12-10 09:00", "2026-12-11 09:00" ].map do |at|
        Original.capture(io: StringIO.new("A nota do dia #{at}."), filename: "notas.md", kind: "documents", captured_at: Time.zone.parse(at)).code
      end.sort
    end

    body, error = mcp_call("brain_read", { path: "notas.md" }, token: mcp_token(:read))
    assert error
    assert_equal "ambiguous", body.dig("error", "code")
    assert_equal codes, body.dig("error", "candidates")
    assert_includes body.dig("error", "message"), codes.first

    body, = mcp_call("brain_read", { path: codes.first }, token: mcp_token(:read))
    assert_includes body["text"], "A nota do dia", "by its code the document still reads"
  end

  test "refuses a path that names no document, and a document whose text Brain cannot read" do
    body, error = mcp_call("brain_read", { path: "RAW/2026/01/01/nada.md" }, token: mcp_token(:read))
    assert error
    assert_equal({ "ok" => false, "error" => { "code" => "not_found", "message" => "caminho RAW/2026/01/01/nada.md não consta" } }, body)

    body, error = mcp_call("brain_read", { path: "/etc/passwd" }, token: mcp_token(:read))
    assert error
    assert_equal "not_found", body.dig("error", "code"), "nothing of the path reaches a folder"

    original = acting_as(:owner) { Original.capture(io: StringIO.new("GIF89a"), filename: "planta.gif", kind: "images", captured_at: Time.zone.parse("2026-12-10 09:00")) }
    body, error = mcp_call("brain_read", { path: original.code }, token: mcp_token(:read))
    assert error
    assert_equal "validation", body.dig("error", "code")
    assert_equal Original::Text.new(original).note, body.dig("error", "message"), "the reader's own words for why there is no text"
  end

  test "says that a PDF could not be read, or has no text, and never answers an empty one as read" do
    read = ->(name, bytes) do
      original = acting_as(:owner) { Original.capture(io: StringIO.new(bytes.b), filename: name) }
      body, error = mcp_call("brain_read", { path: original.code }, token: mcp_token(:read))
      [ original, error ? body.dig("error", "message") : body["text"] ]
    end

    assert_match "Orçamento da reforma", read.call("orcamento.pdf", BakeryPdf.bytes(BakeryPdf::BUDGET)).last
    { "hostil.pdf" => [ BakeryPdf.far_apart, :pdf_memory ], "quebrado.pdf" => [ "%PDF-1.4 nada", :pdf_unreadable ], "escaneado.pdf" => [ BakeryPdf.bytes(BakeryPdf::SCAN), :scanned ],
        "numero.pdf" => [ BakeryPdf.long_number, %i[ pdf_unreadable pdf_memory ] ] }.each do |name, (bytes, why)|
      original, said = read.call(name, bytes)
      words = Array(why).map { I18n.t(it, scope: "originals.text", code: original.code, **Original::Text::LIMITS.call) }
      assert said.in?(words), "#{name}: #{said}"
    end
    begin
      Original::PdfText::TURN.push(true)
      assert_match "está lendo outro PDF", read.call("ocupado.pdf", "%PDF-1.4 outro").last
    ensure
      Original::PdfText::TURN.clear
    end
  end

  test "refuses an unknown, missing or mistyped param as usage, and a number out of its bounds" do
    assert_usage({ extra: 1 }, "brain_overview", "param_unknown", "extra")
    assert_usage({}, "brain_project", "param_missing", "id")
    assert_usage({ days_back: "30" }, "brain_timeline", "param_type", "days_back", type: "integer")
    assert_usage({ days_back: -1 }, "brain_timeline", "param_below", "days_back", min: 0)
    assert_usage({ weeks: 9 }, "brain_wins", "param_above", "weeks", max: 8)
    assert_usage({ weeks: 0 }, "brain_wins", "param_below", "weeks", min: 1)
    assert_usage({ since: "12/01" }, "brain_decisions", "param_date", "since")
    assert_usage({ include_closed: "yes" }, "brain_actions", "param_type", "include_closed", type: "boolean")
    assert_usage({ list: "outras" }, "brain_actions", "param_enum", "list", values: "mine, waiting ou watching")
    assert_usage({ query: "a" * 10_001 }, "brain_search", "param_too_long", "query", max: 10_000)

    body, = mcp_call("brain_overview", {}, token: mcp_token(:read))
    assert_equal "2026-12-14", body["today"]
  end

  test "refuses arguments that are not an object as usage" do
    error = assert_raises(Brain::Error::Usage) { BrainMcp::ReadTools.judge(BrainMcp::ReadTools.find("brain_overview"), "x") }

    assert_equal "arguments", error.details[:field]
  end

  test "escapes every control in the answer, so agent text never drives a terminal" do
    title = "Pão\u2028de\u2029queijo\u0085\e[31m\v"
    acting_as(:owner) { Task.open(title:, prov: "declarado") }

    mcp_rpc "tools/call", { name: "brain_actions", arguments: {} }, token: mcp_token(:read), id: 3
    text = response.parsed_body.dig("result", "content", 0, "text")

    assert_no_match /[\u2028\u2029\u0085\e\v]/, text
    assert_includes text, "\\u2028"
    assert_equal title, JSON.parse(text).find { it["title"].start_with?("Pão") }["title"], "a decoder reads the same text back"
  end

  test "shows every read tool to each presence that reads, and none to a token without the scope" do
    %i[ read write relay unattended ].each do |kind|
      body, error = mcp_call("brain_overview", {}, token: mcp_token(kind))

      assert_not error, kind.to_s
      assert_equal "2026-12-14", body["today"]
    end

    write_only = acting_as(:owner) { AccessToken.issue(name: "Sem leitura", scopes: %w[ write ]) }.token
    assert_not_includes mcp_tools(token: write_only).pluck("name"), "brain_overview"
    body, error = mcp_call("brain_overview", {}, token: write_only)

    assert error
    assert_equal({ "ok" => false, "error" => { "code" => "forbidden_presence", "message" => I18n.t("brain.errors.scope_required", needed: "read") } }, body)
  end

  test "never writes: a read runs under the write guard, with Current set from the token and put back after" do
    BrainMcp::ReadTools.define_singleton_method(:write_something) { |_params| Task.create!(title: "Escrita de leitura", owner: Person.owner, list: "mine", opened_on: Current.today) }
    definition = BrainMcp::ReadTools::Definition.new(name: "brain_overview", params: {}, required: [], reader: :write_something, extension: nil)
    access = BrainMcp::Access.new(token: "", scopes: %w[ read ], presence: "unattended")

    assert_raises(ActiveRecord::ReadOnlyError) { BrainMcp::ReadTools.call(access, definition, {}) }
    assert_not Task.exists?(title: "Escrita de leitura")
    assert_nil Current.presence, "nothing a call set leaks into the next"
    assert_nil Current.via

    seen = nil
    BrainMcp::ReadTools.define_singleton_method(:write_something) { |_params| seen = Current.attributes.slice(:presence, :scopes, :via); {} }
    BrainMcp::ReadTools.call(access, definition, {})
    assert_equal({ presence: "unattended", scopes: %w[ read ], via: "mcp" }, seen)
  ensure
    BrainMcp::ReadTools.singleton_class.remove_method(:write_something) if BrainMcp::ReadTools.respond_to?(:write_something)
  end

  # Issue #112: an agent never takes a fault of Brain's for "não consta".
  test "warns in brain_search's empty answer when records are out of the search, or it failed, and only then" do
    Search.repair
    answer = -> { mcp_call("brain_search", { query: "xyzzy" }, token: mcp_token(:read)).first }
    assert_equal({ "resultado" => "não consta" }, answer.())

    Search.index.remove(tasks(:forno))
    assert_equal({ "resultado" => "não consta", "aviso" => I18n.t("search.doubts.out", count: 1) }, answer.())

    ActiveRecord::Base.connection.execute("DROP TABLE search_records_fts")
    assert_equal({ "resultado" => I18n.t("search.doubts.failed") }, answer.())
  end

  test "answers brain_query's sql read-only, at Brain 2's limits, with the text escaped for a terminal" do
    literal = "com\ttab e \u0085 e \u2028 e \u2029 e acentos ãíç"
    body, error = mcp_call("brain_query", { sql: "SELECT '#{literal}' AS linha" }, token: mcp_token(:read))

    assert_not error
    assert_equal literal, body.first["linha"], "a decoder reads the same text back"
    mcp_rpc "tools/call", { name: "brain_query", arguments: { sql: "SELECT '#{literal}' AS linha" } }, token: mcp_token(:read), id: 3
    text = response.parsed_body.dig("result", "content", 0, "text")
    assert_no_match /[\u2028\u2029\u0085\t]/, text, "the wire carries escapes, never the controls"
    assert_includes text, "\\u2028"

    body, = mcp_call("brain_query", { sql: "WITH cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 2000) SELECT x FROM cnt" }, token: mcp_token(:read))
    assert_equal 500, body.size, "Brain 2's row cap"
    assert_equal({ "x" => 500 }, body.last)

    t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    body, error = mcp_call("brain_query", { sql: "WITH RECURSIVE c(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM c) SELECT COUNT(*) FROM c" }, token: mcp_token(:read))
    assert error
    assert_equal "usage", body.dig("error", "code")
    assert_equal I18n.t("mcp.read_tools.query.sql_heavy"), body.dig("error", "message")
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0, :<, 30, "the deadline, not a hang"
  end

  test "refuses brain_query's writes, pragmas, attach, a second statement and the secret tables as usage" do
    [
      "DELETE FROM actions", "UPDATE actions SET title = 'x'", "INSERT INTO actions (id) VALUES ('x')",
      "DROP TABLE actions", "ATTACH DATABASE 'x' AS other", "PRAGMA table_info(actions)",
      "CREATE TABLE x (id integer)", "VACUUM", "REINDEX", "ALTER TABLE actions RENAME TO y",
      "SELECT 1; SELECT 2", "SELECT * FROM actions; DELETE FROM actions",
      "WITH c AS (SELECT 1) INSERT INTO actions DEFAULT VALUES", "WITH c AS (SELECT 1) REPLACE INTO actions DEFAULT VALUES",
      "SELECT 'depois do update na rota'",
      "SELECT key, value FROM credentials", "SELECT token_digest FROM access_tokens", 'SELECT 1 FROM main."credentials"'
    ].each do |stmt|
      body, error = mcp_call("brain_query", { sql: stmt }, token: mcp_token(:read))

      assert error, stmt
      assert_equal "usage", body.dig("error", "code"), stmt
    end

    assert_equal I18n.t("mcp.read_tools.query.sql_secret"), mcp_call("brain_query", { sql: "SELECT key, value FROM credentials" }, token: mcp_token(:read)).first.dig("error", "message")

    # P4-15: spelled so that no reading of the text sees the table, and the file's raw pages.
    [ "SELECT key, value FROM 'credentials'", %(SELECT 1 AS "'", token_digest FROM access_tokens), "SELECT data FROM sqlite_dbpage" ].each do |stmt|
      body, error = mcp_call("brain_query", { sql: stmt }, token: mcp_token(:read))
      assert error, stmt
      assert_equal I18n.t("mcp.read_tools.query.sql_secret"), body.dig("error", "message"), stmt
    end

    body, error = mcp_call("brain_query", { sql: "select 1" }, token: mcp_token(:read))
    assert_not error, "a lowercase select reads"
    assert_equal [ { "1" => 1 } ], body
  end

  test "answers brain_query's entity and person refusals and its judge, in every presence that reads" do
    body, = mcp_call("brain_query", { entity: "TASK-9999" }, token: mcp_token(:read))
    assert_equal({ "entity" => "TASK-9999", "found" => false }, body)
    body, = mcp_call("brain_query", { entity: "nada que seja código" }, token: mcp_token(:read))
    assert_equal({ "resultado" => "não consta" }, body)
    body, = mcp_call("brain_query", { person: "ninguém" }, token: mcp_token(:read))
    assert_equal({ "resultado" => "não consta" }, body)
    body, error = mcp_call("brain_query", {}, token: mcp_token(:read))
    assert_not error, "no param at all is the actions list"
    assert_kind_of Array, body
    assert body.all? { it.keys == %w[ id title owner list status due due_suggested priority parked project deliverable opened closed last_activity source prov
      is_open is_overdue is_blocked ] }, "Brain 2's actions columns, whatever the database holds"

    assert_usage({ extra: 1 }, "brain_query", "param_unknown", "extra")
    assert_usage({ open: "yes" }, "brain_query", "param_type", "open", type: "boolean")
    assert_usage({ sql: "a" * 10_001 }, "brain_query", "param_too_long", "sql", max: 10_000)

    %i[ read write relay unattended ].each do |kind|
      body, error = mcp_call("brain_query", { sql: "SELECT 1" }, token: mcp_token(kind))

      assert_not error, kind.to_s
      assert_equal [ { "1" => 1 } ], body
    end

    write_only = acting_as(:owner) { AccessToken.issue(name: "Sem leitura", scopes: %w[ write ]) }.token
    assert_not_includes mcp_tools(token: write_only).pluck("name"), "brain_query"
    body, error = mcp_call("brain_query", { sql: "SELECT 1" }, token: write_only)
    assert error
    assert_equal "forbidden_presence", body.dig("error", "code")
  end

  test "keeps brain_query's statement out of the logged params: agent text never becomes a log copy" do
    sql = "SELECT 'encomenda-segredo-demo do forno' AS segredo"
    io = StringIO.new
    logger = ActiveSupport::Logger.new(io).tap { it.level = Logger::INFO }
    owners = [ ActionController::Base, ActiveRecord::Base ].to_h { [ it, it.logger ] }
    owners.each_key { it.logger = logger }
    Rails.logger.broadcast_to(logger)
    body, error = mcp_call("brain_query", { sql: }, token: mcp_token(:read))
    log = io.string

    assert_not error
    assert_equal [ { "segredo" => "encomenda-segredo-demo do forno" } ], body
    assert_includes request.filtered_parameters.dig("params", "arguments").to_s, "[FILTERED]",
      "the statement is a parameter filter's business"
    assert_not_includes log, "encomenda-segredo-demo"
  ensure
    Rails.logger.stop_broadcasting_to(logger)
    owners&.each { |owner, original| owner.logger = original }
  end

  test "keeps every read tool's name reserved from the groups, in Brain 2's list, and named in brain://contract" do
    assert_equal %w[ brain_overview brain_search brain_project brain_person brain_decisions brain_actions brain_timeline brain_wins
      portfolio_overview process opportunity opportunities brain_read brain_query ], BrainMcp::ReadTools.names
    assert_empty BrainMcp::ReadTools.names - BrainMcp::Group::READ_TOOLS
    assert_empty BrainMcp::Group.all.map(&:name) & BrainMcp::ReadTools.names

    mcp_rpc "resources/read", { uri: "brain://contract" }, token: mcp_token(:read), id: 4
    contract = response.parsed_body.dig("result", "contents", 0, "text")
    assert_includes contract, "### `brain_overview`\n\n#{I18n.t("mcp.read_tools.brain_overview")}"
    assert_includes contract, "### `process`\n\n#{I18n.t("mcp.read_tools.process")}"
    assert_includes contract, "### `opportunities`\n\n#{I18n.t("mcp.read_tools.opportunities")}"
    assert_includes contract, "`list` (mine | waiting | watching)"
    assert_includes contract, "sem envelope"
  end

  # ── the portfolio's tools (P4-04b) ────────────────────────────────────────────────────────────────────────────

  test "lists the portfolio's tools only while their extension is on, and refuses a call to one that is off" do
    names = -> { mcp_tools(token: mcp_token(:read)).pluck("name") }

    assert_empty names.call & %w[ portfolio_overview process opportunity opportunities ]
    body, error = mcp_call("process", { id: "PROC-0091" }, token: mcp_token(:read))
    assert error
    assert_equal({ "ok" => false, "error" => { "code" => "not_found",
      "message" => I18n.t("mcp.read_tools.not_on", tool: "process", extension: "processes") } }, body)

    acting_as(:owner) { extensions(:opportunities).turn_on }
    assert_includes names.call, "portfolio_overview"
    assert_equal %w[ opportunities opportunity ], names.call & %w[ opportunity opportunities process ]
    assert_not_includes names.call, "process"

    acting_as(:owner) { extensions(:processes).turn_on }
    assert_includes names.call, "process"
  end

  test "answers portfolio_overview with Brain 2's shape: the counts, the areas, the funnel, the matrix, the ranking and the gaps" do
    acting_as(:owner) { extensions(:opportunities).turn_on; extensions(:processes).turn_on }
    body, error = mcp_call("portfolio_overview", {}, token: mcp_token(:read))

    assert_not error
    assert_equal %w[ counts areas funnel matrix ranking gaps ], body.keys
    assert_equal({ "opportunities" => 2, "prioritized" => 1, "processes" => 2, "gaps" => 5 }, body["counts"])
    assert_equal({ "financeiro" => 0, "producao" => 1, "atendimento" => 1 }, body["areas"].map { [ it["id"], it["opportunities"] ] }.to_h)
    assert_equal({ "id" => "producao", "name" => "Produção", "aliases" => [ "cozinha", "forno" ], "note" => nil, "processes" => 1,
      "opportunities" => 1 }, body["areas"].find { it["id"] == "producao" })
    assert_equal [ "ideia", "triagem", "priorizada", "em-andamento", "piloto", "validando", "entregue", "em-espera", "descartada" ],
      body["funnel"].keys, "Brain 2's funnel order"
    assert_equal({ "triagem" => 1, "priorizada" => 1 }, body["funnel"].select { |_, count| count.positive? })
    assert_equal({ "ganho rápido" => [ "OPP-0092" ], "aposta" => [], "preencher depois" => [], "evitar" => [] }, body["matrix"])
    assert_equal [ { "id" => "OPP-0092", "title" => "Lembrete automático do levain", "area" => "producao", "status" => "priorizada",
      "score" => 60, "ice_suggested" => true, "quadrant" => "ganho rápido" } ], body["ranking"]
    assert_equal({ "areas_without_process" => [ "atendimento" ],
      "processes" => [ { "id" => "PROC-0091", "gaps" => [ "sem playbook" ] }, { "id" => "PROC-0092", "gaps" => [ "sem playbook" ] } ],
      "no_ice" => [ "OPP-0091" ], "ice_suggested" => [ "OPP-0092" ], "stale" => [], "total" => 5 }, body["gaps"])
  end

  test "answers portfolio_overview with the processes' lines only while processes is on" do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    body, = mcp_call("portfolio_overview", {}, token: mcp_token(:read))

    assert_equal({ "opportunities" => 2, "prioritized" => 1, "gaps" => 2 }, body["counts"], "no process count is known")
    assert_not_includes body["areas"].first.keys, "processes"
    assert_equal({ "no_ice" => [ "OPP-0091" ], "ice_suggested" => [ "OPP-0092" ], "stale" => [], "total" => 2 }, body["gaps"])
  end

  test "answers portfolio_overview with an empty portfolio: zeros, empty quadrants, the registration gaps" do
    acting_as(:owner) do
      extensions(:opportunities).turn_on
      extensions(:processes).turn_on
      Opportunities::Opportunity.find_each(&:destroy!)
    end
    body, = mcp_call("portfolio_overview", {}, token: mcp_token(:read))

    assert_equal({ "opportunities" => 0, "prioritized" => 0, "processes" => 2, "gaps" => 3 }, body["counts"])
    assert_equal({ "ganho rápido" => [], "aposta" => [], "preencher depois" => [], "evitar" => [] }, body["matrix"])
    assert_equal [], body["ranking"]
    assert_equal({ "areas_without_process" => [ "atendimento" ],
      "processes" => [ { "id" => "PROC-0091", "gaps" => [ "sem playbook" ] }, { "id" => "PROC-0092", "gaps" => [ "sem playbook" ] } ],
      "no_ice" => [], "ice_suggested" => [], "stale" => [], "total" => 3 }, body["gaps"])
  end

  test "answers process with Brain 2's ficha, its gaps and the opportunities that would improve it" do
    acting_as(:owner) { extensions(:opportunities).turn_on; extensions(:processes).turn_on }
    body, error = mcp_call("process", { id: "PROC-0091" }, token: mcp_token(:read))

    assert_not error
    assert_equal %w[ added area docs duration_min executor_names executors gaps hours_month id io last_activity maturity notes
      opportunities owner owner_name pains per_month playbook prov recurrence retired_reason source status title tools ],
      body.keys.sort
    assert_equal({ "id" => "PROC-0091", "title" => "Alimentar o levain", "area" => "producao", "status" => "ativo", "owner" => "heitor-demo",
      "owner_name" => "Heitor-demo", "executors" => [ "heitor-demo", "marina-demo" ], "executor_names" => [ "Heitor-demo", "Marina-demo" ],
      "recurrence" => "diaria", "per_month" => nil, "duration_min" => 30, "hours_month" => 21.0, "tools" => [], "io" => nil, "pains" => [],
      "maturity" => nil, "notes" => [], "docs" => [], "playbook" => nil, "gaps" => [ "sem playbook" ], "retired_reason" => nil,
      "source" => "painel", "prov" => "declarado", "added" => nil, "last_activity" => nil, "opportunities" => [ "OPP-0092" ] }, body)

    body, = mcp_call("process", { id: "PROC-0092" }, token: mcp_token(:read))
    assert_equal 6.0, body["hours_month"], "8 runs on demand × 45 min × at least 1 executor"
    assert_equal [], body["opportunities"], "no opportunity improves it"

    body, error = mcp_call("process", { id: "PROC-9999" }, token: mcp_token(:read))
    assert error
    assert_equal({ "ok" => false, "error" => { "code" => "not_found", "message" => "processo PROC-9999 não consta" } }, body)
  end

  test "answers process with opportunities nil while opportunities is off" do
    acting_as(:owner) { extensions(:processes).turn_on }
    body, error = mcp_call("process", { id: "PROC-0091" }, token: mcp_token(:read))

    assert_not error
    assert_nil body["opportunities"], "nil, not []: with the extension off nothing is known, not nothing to improve"
  end

  test "answers opportunity with Brain 2's ficha, the rubric beside it when asked, and the process while processes is on" do
    acting_as(:owner) { extensions(:opportunities).turn_on; extensions(:processes).turn_on }
    body, error = mcp_call("opportunity", { id: "OPP-0092" }, token: mcp_token(:read))

    assert_not error
    assert_equal %w[ added area by confidence deliverable deliverable_title docs ease evidence evidence_count gain goal goal_title
      hours_saved ice_reason ice_suggested id impact kind kind_label last_activity notes people people_names problem process
      project project_progress project_title promoted prov quadrant score source status status_history suggestion title ],
      body.keys.sort
    assert_equal({ "id" => "OPP-0092", "kind_label" => "Melhoria de processo", "status" => "priorizada", "impact" => 3,
      "confidence" => 4, "ease" => 5, "score" => 60, "ice_suggested" => true, "ice_reason" => "o caderno do forno mostra três perdas no mês",
      "quadrant" => "ganho rápido", "process" => "PROC-0091", "promoted" => "", "status_history" => [], "notes" => [], "docs" => [],
      "people" => [], "evidence" => [ "SRC-0001" ], "evidence_count" => 1, "by" => nil, "added" => nil, "last_activity" => nil },
      body.slice(*%w[ id kind_label status impact confidence ease score ice_suggested ice_reason quadrant process promoted
        status_history notes docs people evidence evidence_count by added last_activity ]))
    assert_not_includes body.keys, "ice_rubric"

    body, = mcp_call("opportunity", { id: "OPP-0092", rubric: true }, token: mcp_token(:read))
    rubric = body["ice_rubric"]
    assert_equal %w[ success_measures principles axes ], rubric.keys
    assert_equal [ "a", "horas economizadas e processos redesenhados" ], rubric["success_measures"].first
    impact = rubric["axes"]["impact"]
    assert_equal({ "name" => "Impacto", "question" => "Quanto isso move o ponteiro se der certo?", "extra_col" => "Redução de horas/mês",
      "links_col" => "Vínculo com o seu sucesso" }, impact.slice("name", "question", "extra_col", "links_col"), "Brain 2's keys")
    assert_equal [ 5, 4, 3, 2, 1 ], impact["levels"].map { it["n"] }
    assert_equal %w[ n label criterion anchor link ], impact["levels"].first.keys

    body, = mcp_call("opportunity", { id: "OPP-0091" }, token: mcp_token(:read))
    assert_nil body["quadrant"], "no ICE, no quadrant"
    assert_nil body["process"], "nothing improves it"

    body, error = mcp_call("opportunity", { id: "OPP-9999" }, token: mcp_token(:read))
    assert error
    assert_equal({ "ok" => false, "error" => { "code" => "not_found", "message" => "oportunidade OPP-9999 não consta" } }, body)
  end

  test "answers opportunities with Brain 2's rows, the highest ICE first, filtered by stage and by an area's any name" do
    acting_as(:owner) { extensions(:opportunities).turn_on; extensions(:processes).turn_on }
    body, error = mcp_call("opportunities", {}, token: mcp_token(:read))

    assert_not error
    assert_equal [ "OPP-0092", "OPP-0091" ], body.map { it["id"] }, "60 before no score"
    assert_equal %w[ added area by confidence deliverable deliverable_title ease evidence evidence_count gain goal goal_title
      hours_saved ice_reason ice_suggested id impact kind kind_label last_activity people people_names problem process
      project project_progress project_title promoted prov quadrant score source status suggestion title ],
      body.first.keys.sort, "the ficha without its status history, documents or notes"

    assert_equal [ "OPP-0091" ], ids_of("opportunities", { status: "triagem" })
    assert_equal [], ids_of("opportunities", { status: "não existe" }), "a stage nothing holds answers nothing"
    assert_equal [ "OPP-0092" ], ids_of("opportunities", { area: "producao" })
    assert_equal [ "OPP-0092" ], ids_of("opportunities", { area: "Cozinha" }), "an alias, folded"
    assert_equal [], ids_of("opportunities", { area: "nada" })
  end

  test "answers the portfolio's tools to every presence that reads" do
    acting_as(:owner) { extensions(:opportunities).turn_on; extensions(:processes).turn_on }

    %i[ read write relay unattended ].each do |kind|
      body, error = mcp_call("opportunities", {}, token: mcp_token(kind))

      assert_not error, kind.to_s
      assert_equal [ "OPP-0092", "OPP-0091" ], body.map { it["id"] }
    end
  end

  test "escapes every control in the portfolio's answers, so agent text never drives a terminal" do
    acting_as(:owner) do
      extensions(:opportunities).turn_on
      extensions(:processes).turn_on
      Opportunities::Opportunity.add(title: "Pão de queijo anotado", area: "producao", kind: "melhoria-de-processo",
        problem: "Pão#{0x2028.chr(Encoding::UTF_8)}de#{0x2029.chr(Encoding::UTF_8)}queijo#{0x85.chr(Encoding::UTF_8)}#{27.chr}[31mvermelho#{11.chr} a nota",
        prov: "declarado")
    end

    mcp_rpc "tools/call", { name: "opportunities", arguments: { area: "producao" } }, token: mcp_token(:read), id: 3
    text = response.parsed_body.dig("result", "content", 0, "text")

    assert_no_match /[\u2028\u2029\u0085\e\v]/, text
    problem = JSON.parse(text).find { it["title"] == "Pão de queijo anotado" }["problem"]
    assert_equal "Pão\u2028de\u2029queijo\u0085\e[31mvermelho\v a nota", problem, "a decoder reads the same text back"
  end

  test "refuses in words a call whose text is no UTF-8, and a date of two hundred digits" do
    [ [ "brain_search", { query: "XX" } ], [ "brain_actions", { owner: "XX" } ], [ "brain_tasks", { action: "show", params: { id: "XX" } } ] ].each do |tool, arguments|
      post "/mcp", params: { jsonrpc: "2.0", id: 1, method: "tools/call", params: { name: tool, arguments: } }.to_json.sub("XX", "\xFF"), headers: mcp_headers(mcp_token(:read))
      result = response.parsed_body.fetch("result")

      assert_equal [ true, "usage", I18n.t("brain.errors.json_malformed") ], [ result["isError"], *JSON.parse(result.dig("content", 0, "text"))["error"].values_at("code", "message") ], tool
    end
    assert_usage({ since: "1" * 200 }, "brain_decisions", "param_date", "since")
  end

  test "refuses the portfolio's tools' unknown, missing and mistyped params as usage" do
    acting_as(:owner) { extensions(:opportunities).turn_on; extensions(:processes).turn_on }

    assert_usage({ extra: 1 }, "portfolio_overview", "param_unknown", "extra")
    assert_usage({}, "process", "param_missing", "id")
    assert_usage({ id: "OPP-0092", rubric: "sim" }, "opportunity", "param_type", "rubric", type: "boolean")
    assert_usage({ id: "P" * 10_001 }, "opportunity", "param_too_long", "id", max: 10_000)
    assert_usage({ area: 1 }, "opportunities", "param_type", "area", type: "string")
  end

  private
    def ids_of(tool, arguments)
      body, = mcp_call(tool, arguments, token: mcp_token(:read))
      body.map { it["id"] }
    end

    # The refusal in the command layer's own words, for the key and its interpolations.
    def assert_usage(arguments, tool, key, field, **with)
      body, error = mcp_call(tool, arguments, token: mcp_token(:read))

      assert error, "#{tool} #{arguments.inspect}"
      assert_equal({ "code" => "usage", "message" => I18n.t(key, scope: "brain.errors", field:, **with), "field" => field }, body["error"], "#{tool} #{arguments.inspect}")
    end
end
