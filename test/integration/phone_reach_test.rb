require "test_helper"
require "support/phone_door"
require "turbo/broadcastable/test_helper"

# What a phone he let in may do, and what it may not (ADR-0035 items 9 and 10; Q-144's option A): the two lists written out, and each
# refusal asked for through the real door.
class PhoneReachTest < ActionDispatch::IntegrationTest
  include PhoneDoor, DiskFixtures, Turbo::Broadcastable::TestHelper

  COMMANDS = %w[ actions.close actions.drop actions.open actions.park actions.reopen actions.unpark actions.update decisions.add deliveries.record
    events.undo forms.preview inbox.note plan.tree questions.answer ].freeze
  PAGES = %w[ decisions#index decisions#new decisions#show documents#index documents#show documents/notes#new form_options#show goals#show home#show
    people#index people#show phone_icons#show proposals#show questions#show reviews#index tasks#edit tasks#index tasks#new tasks#show tasks/closures#new
    timelines#show wins#index wins#new wins#show ].freeze

  # What is his in person, or what a phone is never given, by what it is.
  REFUSED = {
    "restore" => [ "POST", "/configuracoes/backup/restauracao" ], "erase a kept Brain" => [ "DELETE", "/configuracoes/backup/restauracao" ],
    "a memory key" => [ "PATCH", "/configuracoes/memoria/chaves/decider" ], "try another memory server" => [ "POST", "/configuracoes/memoria/outro-servidor/teste" ],
    "the memory to another server" => [ "POST", "/configuracoes/memoria/outro-servidor" ], "the memory back" => [ "DELETE", "/configuracoes/memoria/outro-servidor" ], "an extension's key" => [ "PATCH", "/configuracoes/extensoes/batches/chave" ],
    "the import's keys" => [ "POST", "/configuracoes/instancia/importar/chaves" ], "a token" => [ "POST", "/configuracoes/agentes/tokens" ],
    "developer mode" => [ "POST", "/configuracoes/extensoes/modo-desenvolvedor" ], "uninstall" => [ "POST", "/configuracoes/instancia/desinstalar" ],
    "import" => [ "POST", "/configuracoes/instancia/importar" ], "connect an agent" => [ "POST", "/configuracoes/agentes/codex/conexao" ],
    "authorise a terminal" => [ "POST", "/configuracoes/agentes/autorizar" ], "another phone's code" => [ "POST", "/configuracoes/celular/codigo" ],
    "another phone's yes" => [ "POST", "/configuracoes/celular/autorizacao" ], "the page of his phones" => [ "GET", "/configuracoes/celular" ],
    "the pairing's state" => [ "GET", "/configuracoes/celular.json" ], "what waits, refused" => [ "DELETE", "/configuracoes/celular/codigo" ], "the way on" => [ "POST", "/configuracoes/celular/caminho" ],
    "the way off" => [ "DELETE", "/configuracoes/celular/caminho" ], "a program of his" => [ "POST", "/configuracoes/celular/programa" ], "its own access" => [ "DELETE", "/configuracoes/celular/aparelhos/1" ], "its own name" => [ "PATCH", "/configuracoes/celular/aparelhos/1" ],
    "every phone's access" => [ "DELETE", "/configuracoes/celular/acesso" ], "his phones, as an agent reads them" => [ "GET", "/configuracoes/celular/aparelhos.json" ], "turn an extension on" => [ "POST", "/configuracoes/extensoes/processes/ligar" ],
    "a door's switch" => [ "POST", "/configuracoes/portas/docs/chave" ], "send an export" => [ "POST", "/exportacoes/PUB-0001/envio" ],
    "save a file" => [ "POST", "/exportacoes" ], "download" => [ "GET", "/documentos/SRC-0901/baixar" ], "the plan" => [ "POST", "/planejamento/GOAL-91/projetos" ],
    "a goal" => [ "DELETE", "/planejamento/GOAL-91" ], "a batch" => [ "POST", "/revisao/aceite-em-lote" ], "accept" => [ "POST", "/revisao/PROP-0901/aceite" ],
    "a file his browser sends" => [ "POST", "/documentos/envios" ], "an agent on the inbox" => [ "POST", "/documentos/processamento" ], "an agent on an answer" => [ "POST", "/revisao/ASK-0901/retomada" ],
    "a page of an opportunity, written by an agent in his Drive" => [ "POST", "/opportunity_drive/page_suggest" ],
    "a round" => [ "POST", "/configuracoes/rotina/auto-sync/rodada" ], "the theme" => [ "PATCH", "/configuracoes/aparencia/tema" ],
    "Configurações" => [ "GET", "/configuracoes" ], "Privacidade" => [ "GET", "/configuracoes/privacidade" ], "a run" => [ "GET", "/execucoes/1" ],
    "a question to the memory" => [ "POST", "/perguntas" ], "the catalog" => [ "GET", "/commands" ], "a new session" => [ "GET", "/session/new" ]
  }.freeze

  setup do
    open_way
    @secret, @device = authorized
  end

  test "opens to a phone the commands and pages of the list, and nothing that says nothing" do
    Rails.application.eager_load!
    open = Rails.application.routes.routes.filter_map do |route|
      name, action = route.defaults.values_at(:controller, :action)
      next if name.nil? || name.start_with?("rails/", "active_storage/", "action_mailbox/", "turbo/", "extension_")

      controller = "#{name.camelize}Controller".constantize
      "#{name}##{action}" if controller <= ApplicationController && controller.open_to_a_phone?(action, verb: route.verb, params: {})
    end
    commands = Brain::Commands::Catalog.entries.select { it.presence.fetch("phone") == "allowed" }

    assert_equal COMMANDS, commands.map(&:name)
    assert_equal (PAGES + commands.map { "#{it.declaration.controller_path}##{it.declaration.action}" }).uniq.sort, open.uniq.sort
    assert_empty commands.select { it.kind.in?(%w[ door approval ]) || it.gate.in?(%w[ exact_payload structural reason typed_consent ]) }.map(&:name)
  end

  test "a word opens no door, no yes and no gate past a look, and a controller says nothing for the one that inherits from it" do
    word = ->(**said) { Brain::Commands::Declaration.build("testes.palavra", controller_path: "testes", action: "create", example: {}, ui: true, inverse: "events.undo", phone: true,
      params: { reason: { type: :string } }, **{ kind: :fact }.merge(said)).phone? }

    assert word.(), "a fact"
    assert word.(kind: :owner_act, gate: :confirm)
    [ { kind: :door }, { kind: :approval }, { gate: :exact_payload }, { gate: :structural }, { gate: :reason }, { gate: :typed_consent }, { agent_only: true }, { in_person: true }, { phone: false } ].each do |said|
      assert_not word.(**said), said.inspect
    end
    assert_raises(ArgumentError) { word.(phone: %i[ outro ]) }
    assert_raises(ArgumentError) { word.(phone: "true") }
    assert word.(phone: []), "with nothing to give"

    child = Class.new(TasksController) { def self.controller_path = "testes" }
    [ "index", "create" ].each do |action|
      assert TasksController.open_to_a_phone?(action, verb: "GET", params: {})
      assert_not child.open_to_a_phone?(action, verb: "GET", params: {}), action
    end
  end

  test "gives a phone no param that no form shows: a command with one lists what a phone gives, and never that one" do
    word = ->(phone, **param) { Brain::Commands::Declaration.build("testes.palavra", controller_path: "testes", action: "create", kind: :fact, example: {}, ui: true, inverse: "events.undo", phone:,
      params: { title: :string, **param }) }

    [ { win: { type: :string, input: :none } }, { prov: :string }, { source: :string } ].each do |unshown|
      [ true, unshown.keys, [ :title, *unshown.keys ] ].each { |phone| assert_raises(ArgumentError, "#{phone} with #{unshown}") { word.(phone, **unshown) } }
      assert_equal [ true, false ], word.(%i[ title ], **unshown).then { |said| [ said.phone_takes?("title"), said.phone_takes?(unshown.keys.first) ] }
    end
    assert word.(true, code: { type: :string, input: :hidden }).phone_takes?("code"), "the form carries it"

    Brain::Commands::Catalog.entries.map(&:declaration).select(&:phone?).each do |said|
      said.params.each { |param, spec| assert_not said.phone_takes?(param), "#{said.name}: #{param}" if spec[:input] == :none || param.in?(%w[ prov source ]) }
    end
  end

  test "refuses what a form does not show him: the win of a closed task, whose copy it is, why a date" do
    task = Task.find_by!(code: "TASK-0901")
    win = in_person { Win.record(title: "Forno comprado", impact: "Assa o dobro", ref: task.code) }

    [ [ "conclusao", win: "Trocado por outro" ], [ "conclusao", impact: "nenhum" ], [ "conclusao", how: "assim", signal: "owner_said" ], [ "conclusao", documents: [ "SRC-0901" ] ],
      [ "descarte", reason: "repetida", duplicate_of: "TASK-0902" ], [ "reabertura", reason: "falta", prov: "doc" ], [ "depois", source: "SRC-0901" ] ].each do |act, params|
      assert_no_difference(-> { Event.count }, params) { assert_equal 403, ask("POST", "/tarefas/#{task.code}/#{act}", params: { task: params }).status, params }
    end
    assert_no_difference(-> { Task.count }) { assert_refused_there ask("POST", "/tarefas", params: { task: { title: "Pedir a farinha", due_reason: "o banco pediu" } }), "due_reason" }
    assert_equal [ "Forno comprado", "Assa o dobro" ], win.reload.values_at(:title, :impact)
  end

  test "refuses each act that is his in person, in words that say where to do it, and changes nothing" do
    REFUSED.each do |what, (verb, path)|
      assert_no_difference(-> { [ Event.count, Run.count, Approval.count ].sum }, what) { assert_refused_there ask(verb, path), what }
    end
  end

  test "refuses it by the JSON face, by a form's _method and in a frame just the same" do
    answer = ask("POST", "/configuracoes/instancia/desinstalar.json", HTTP_ACCEPT: "application/json")
    assert_equal [ 403, "forbidden_presence", I18n.t("autonomy.refusals.phone") ], [ answer.status, *JSON.parse(answer.body)["error"].values_at("code", "message") ]
    assert_refused_there ask("POST", "/planejamento/GOAL-91", params: { _method: "delete" }), "_method"
    assert_refused_there ask("POST", "/tarefas/TASK-0901/unificacao.json"), "json"

    framed = ask("GET", "/atividade", HTTP_TURBO_FRAME: "activity-entries")
    assert_refused_there framed, "frame"
    assert_match(/<turbo-frame id="activity-entries">/, framed.body)
    assert_no_match(/<img/, ask("GET", "/atividade", HTTP_TURBO_FRAME: %("><img src=x>)).body)
  end

  test "says nothing of what was asked, and an address nobody has is the same empty 404" do
    answer = ask("POST", "/configuracoes/instancia/importar", params: { import: { folder: "/Users/marina-demo/brain" } })
    assert_no_match(/marina-demo|instancia|importar/i, answer.body)
    assert_refused_there ask("GET", "/portfolio"), "the extension is off, and Ligar is the computer's"
    asked = Rack::MockRequest.env_for("/configuracoes/privacidade", "HTTP_HOST" => HOST, "HTTP_COOKIE" => "#{Phone::Door::COOKIE}=#{@secret}", "REMOTE_ADDR" => "127.0.0.1", "puma.socket" => Listener.new(PORT), "REQUEST_URI" => "/configuracoes/privacidade")
    Rails.application.call(asked)
    assert_equal "/celular/recusa", asked["REQUEST_URI"], "nor in what a log reads"
    [ "/nada", "/mcp", "/up", "/rails/active_storage/blobs/redirect/x/y", "/tarefas/", "//tarefas", "/tarefas%2Fnova", "/./tarefas", "/tarefas?x" ].each { assert_nothing ask("GET", "/", PATH_INFO: it), it }
  end

  test "keeps the phone in the events of what he did, which no agent alone takes back" do
    task = Task.find_by!(code: "TASK-0901")
    answer = ask("POST", "/tarefas/#{task.code}/descarte", params: { task: { reason: "já foi feito" } })
    assert_equal 303, answer.status, answer.body.first(300)

    event = Event.where(eventable: task, action: "task_dropped").order(:id).last
    assert_equal [ @device, "owner", "declarado", "celular" ], [ event.device, event.presence, event.prov, event.source ]
    assert_includes @device.events_from_it, event
    assert event.by_owner?
    Current.set(presence: "agent", actor_name: "claude-code") do
      assert_raises(Brain::Error::GateRequired) { Event.undo_together([ event ], prov: "observado", source: "conversa") }
      assert_raises(Brain::Error::GateRequired) { task.reload.reopen(reason: "ainda falta", prov: "observado", source: "conversa") }
    end
  end

  test "takes back from a phone what was done from one, and nothing done at the computer" do
    task = Task.find_by!(code: "TASK-0901")
    ask("POST", "/tarefas/#{task.code}/descarte", params: { task: { reason: "já foi feito" } })
    dropped = Event.where(eventable: task).order(:id).last
    here = in_person { Task.open(title: "Conferir a massa", list: "mine") && Event.order(:id).last }
    assert_equal({ here.id => nil, dropped.id => :undoable }, Current.set(presence: "owner", via: "phone", device: @device) { Event.undo_states([ here, dropped ]) })
    assert_equal :undoable, in_person { here.undo_state }, "at the computer"

    assert_refused_there ask("POST", "/eventos/#{here.id}/desfazer"), "the computer's"
    assert_refused_there ask("POST", "/eventos/#{dropped.id}/desfazer", params: { together: [ here.id.to_s ] }), "one of the two"
    assert_equal "descartada", task.reload.status
    assert_equal 303, ask("POST", "/eventos/#{dropped.id}/desfazer").status
    assert_not_equal "descartada", task.reload.status
    assert_equal @device, Event.order(:id).last.device
  end

  test "gives a task its text, list and date from a phone, and no other field" do
    task = Task.find_by!(code: "TASK-0901")
    assert_equal 303, ask("PATCH", "/tarefas/#{task.code}", params: { task: { title: "Pedir a farinha" } }).status
    assert_equal "Pedir a farinha", task.reload.title
    assert_refused_there ask("PATCH", "/tarefas/#{task.code}", params: { task: { title: "Outro", priority: "alta" } }), "another field"
    assert_equal 403, ask("PATCH", "/tarefas/#{task.code}.json", **json(priority: "alta")).status
    assert_equal "Pedir a farinha", task.reload.title

    form = Nokogiri::HTML(ask("GET", "/tarefas/#{task.code}/editar").body)
    assert_equal %w[ task[due] task[list] task[title] ], form.css("#form-dialog [name^='task[']").map { it["name"] }.uniq.sort
  end

  test "answers a question from a phone with no approval, and never one that lets an agent do more" do
    question = Question.find_by!(code: "ASK-0901")
    shown = ask("POST", "/revisao/#{question.code}/resposta", params: { answer: "caio-demo" })
    ticket = Nokogiri::HTML(shown.body).at_css("[name='gate[ticket]']")&.[]("value")
    assert ticket, "the look before the act: #{shown.status}"

    assert_no_difference(-> { Approval.count }) do
      assert_equal 303, ask("POST", "/revisao/#{question.code}/resposta", params: { answer: "caio-demo", gate: { ticket: } }).status
    end
    assert_equal [ "respondida", @device ], [ question.reload.status, question.events.order(:id).last.device ]

    allowing = acting_as(:system) { Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Bash", detail: "git status --short") ], run: runs(:resumed_agent)) }.sole
    assert_refused_there ask("POST", "/revisao/#{allowing.code}/resposta", params: { answer: Question::ALLOW_ALWAYS }), "a rule"
    Current.set(presence: "owner", via: "phone", device: @device, for_a_phone: true) do
      assert_raises(Brain::Error::ForbiddenPresence) { allowing.respond(answer: Question::ALLOW_ALWAYS) }
    end
    assert_predicate allowing.reload, :pending?
  end

  test "tells his phone's pages that something changed, and never what" do
    page = Nokogiri::HTML(ask("GET", "/").body)
    names = page.css("turbo-cable-stream-source").map { Turbo::StreamsChannel.verified_stream_name(it["signed-stream-name"]) }
    assert_equal [ "phone_pages" ], names

    said = capture_turbo_stream_broadcasts(:phone_pages) { in_person { Task.open(title: "Conferir a massa", list: "mine") } }
    assert_equal [ "refresh" ], said.map { it["action"] }.uniq
  end

  test "runs an extension's fact that says a phone may, and never its door, nor what says nothing" do
    [ "/batches/bake.json", "/batches/discard.json", "/batches/list.json" ].zip(%w[ POST POST GET ]) { |path, verb| assert_refused_there ask(verb, path, **json({})), path }

    say "batches.bake", phone: %i[ title ]
    answer = ask("POST", "/batches/bake.json", **json(title: "Broa de fubá"))
    assert_equal 200, answer.status, answer.body
    assert_equal [ "extension", @device, true ], Event.order(:id).last.then { [ it.actor_kind, it.device, it.by_owner? ] }
    assert_equal :device, Phone::Door.open_to("POST", "/batches/bake")
    Extension.where(name: "batches").update_all(enabled: false)
    assert_equal :computer, Phone::Door.open_to("POST", "/batches/bake"), "its extension is off"
    Extension.where(name: "batches").update_all(enabled: true)

    say "batches.bake", phone: %i[ title ], kind: "door", gate: "exact_payload"
    assert_refused_there ask("POST", "/batches/bake.json", **json(title: "Broa de milho")), "a door"
  end

  test "refuses a command that another one calls, when a phone may not run it by itself" do
    in_a_phone = { presence: "owner", via: "phone", device: @device, for_a_phone: true }

    Current.set(in_a_phone) do
      refused = BrainMcp::InternalDispatch.nested(method: "POST", path: "/pessoas.json", params: { name: "Heitor-demo Filho" })
      assert_equal [ 403, "forbidden_presence" ], [ refused[:status], refused[:body].dig("error", "code") ]
      page = BrainMcp::InternalDispatch.nested(method: "GET", path: "/atividade")
      assert_equal [ 403, "forbidden_presence" ], [ page[:status], page[:body].dig("error", "code") ], "a page, which no command's word refuses"
      made = BrainMcp::InternalDispatch.nested(method: "POST", path: "/tarefas.json", params: { title: "Ligar para a farinheira" })
      assert_equal 201, made[:status], made[:body]
    end
    assert_equal @device, Event.order(:id).last.device
  end

  # The door is the first to ask, and the action asks again: here the request got past the door.
  test "is refused by the action itself, were the door to let it by" do
    visit = Phone::Door::Visit.new(Phone::Way.open, @device)
    past = ->(verb, path, **more) { Rack::MockRequest.new(Rails.application).request(verb, path, "HTTP_HOST" => "localhost", "HTTP_ACCEPT" => "text/html", "HTTP_USER_AGENT" => IPHONE, PhonePortGuard::VISIT => visit, **more) }

    assert_equal 200, past.("GET", "/tarefas").status
    [ [ "GET", "/configuracoes/privacidade" ], [ "GET", "/atividade" ], [ "POST", "/configuracoes/celular/codigo" ], [ "GET", "/configuracoes/celular" ], [ "POST", "/exportacoes" ] ].each do |verb, path|
      assert_refused_there past.(verb, path), path
    end
  end

  test "writes nothing by a command that reads, nor by an act no command opens to a phone" do
    task = Task.find_by!(code: "TASK-0901")
    just_before(Form::Preview, :read) { task.update_columns(title: "Trocado") }
    assert_raises(ActiveRecord::ReadOnlyError) { ask("GET", "/formularios/previa.json?kind=due&text=sex", HTTP_ACCEPT: "application/json") }
    assert_not_equal "Trocado", task.reload.title
    assert_equal 200, ask("GET", "/formularios/previa.json?kind=due&text=sex", HTTP_ACCEPT: "application/json").status

    assert_nil Task.declared_acts["anotada_a_parte"]
    Current.set(presence: "owner", via: "phone", device: @device) do
      assert_raises(Brain::Error::ForbiddenPresence) { task.track_event(:anotada_a_parte) }
    end
    assert in_person { task.track_event(:anotada_a_parte) }
  end

  test "shows him a goal with no Exportar, whose tab names a folder of his" do
    page = Nokogiri::HTML(ask("GET", "/planejamento/GOAL-91?aba=exportar").body)
    assert_empty page.css("a[href*='aba=exportar']")
    assert_equal "visao", page.at_css("[role=tab][aria-selected=true], .tab-active")["href"].to_s[/aba=(\w+)/, 1] || "visao"
    assert_equal Nokogiri::HTML(ask("GET", "/planejamento/GOAL-91").body).at_css("main").text.squish, page.at_css("main").text.squish
  end

  test "keeps every act in person from a phone in the model too, whoever let it get there" do
    Current.set(presence: "owner", via: "phone", device: @device, for_a_phone: true) do
      assert_raises(Brain::Error::ForbiddenPresence) { Device.start_pairing }
      assert_raises(Brain::Error::ForbiddenPresence) { Phone::Way.turn_on("batches") }
      assert_raises(Brain::Error::ForbiddenPresence) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
      assert_raises(Brain::Error::ForbiddenPresence) { Autonomy::Policy.authorize("door", action: "x") }
      assert_raises(Brain::Error::ForbiddenPresence) { Autonomy::Policy.authorize("approval", action: "x") }
      Run.kinds.each_key { |kind| assert_raises(Brain::Error::ForbiddenPresence, kind) { Run.start(kind) } }
    end
  end

  private
    def ask(verb, address, **options)
      path, query = address.split("?", 2)
      door(verb, path, cookie: @secret, **{ QUERY_STRING: query }.compact, **options)
    end

    def json(params) = { "rack.input": StringIO.new(params.to_json), CONTENT_LENGTH: params.to_json.bytesize.to_s, CONTENT_TYPE: "application/json", HTTP_ACCEPT: "application/json" }

    # What the extension says of its command, as if its engine had said it.
    def say(name, **words)
      registry = Brain::Extensions.registry
      entry = registry.entries(:command).find { it.key == name }
      spoken = entry.with(attributes: entry.attributes.merge(words))
      commands = registry.entries(:command).map { it.key == name ? spoken : it }
      registry.define_singleton_method(:entries) { |point| point == :command ? commands : super(point) }
      registry.define_singleton_method(:command) { |key| commands.find { it.key == key } }
    end

    def assert_refused_there(answer, message)
      assert_equal 403, answer.status, message
      if answer["content-type"].include?("json")
        assert_equal "forbidden_presence", JSON.parse(answer.body).dig("error", "code"), message
      else
        assert_match "Faça no computador", answer.body, message
        assert_no_match(/forbidden_presence/, answer.body, message)
      end
    end
end
