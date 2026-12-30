require "test_helper"

# The one yes of his that stays (J-05: "approved once") and the folders a round of Auto-sync makes under it (P6-06b, ADR-0033 items 11 to 15), with nobody present.
# The agent and the Drive are fake.
class OpportunityFoldersRoundTest < ActionDispatch::IntegrationTest
  include FakeDrive, QueryCounting, ConnectorsAlone

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  LOOKS, MAKES = %w[ get_file_metadata search_files ], %w[ create_file get_file_metadata search_files ]
  NOT_GIVEN = [ "skipped", "Você não deixou o Auto-sync criar pastas: cada uma espera o seu sim, em Pastas no Drive." ].freeze
  ENDED = [ "skipped", "O sim que deixava o Auto-sync criar pastas não vale mais. Nada foi ao Drive: dê outro em Pastas no Drive, se quiser." ].freeze
  NONE = [ "skipped", "Nenhuma pasta de oportunidade para criar." ].freeze

  setup { open_the_drive }

  test "without his yes a round asks nothing of any agent, and the door being open is not that yes" do
    assert_equal NOT_GIVEN, round
    assert_empty turns
    assert_empty EgressEntry.door_runs
  end

  test "he gives it in person, on a sheet that says what goes with nobody asked, where, by whom, how often and how it stops" do
    ask_for_sync
    assert_response :unprocessable_content
    [ "sem perguntar a você", "Vale também para uma oportunidade que um agente registrar sem ninguém por perto", "essa pessoa provavelmente verá cada pasta nova", "Só a pasta que o agente já estiver criando ainda pode aparecer", "vazia, direto nesta pasta de oportunidades", "No máximo 5 por rodada", "em cada horário de Rotina", "Sincronizar agora", "ele não cria de novo", "pergunta a você, em Revisão", "não compartilha",
      "aperte Parar em Pastas no Drive", "a pasta #{ROOT} do seu Drive, pelo agente Claude Code" ].each { assert_match it, response.body }
    assert_equal NOT_GIVEN, round

    accept_sync
    assert_equal "on", state
    assert_empty turns, "the yes itself sends nothing"
    yes = Approval.standing.sole
    assert_equal [ drive_door, "ui", "owner", "opportunity_drive.sync" ], [ yes.approvable, yes.via, yes.presence, yes.command ]
    assert_equal %w[ approval_granted door_setting_folders_let ], Event.where(id: ..Event.maximum(:id)).order(:id).last(3).pluck(:action).uniq.sort

    ask_for_sync
    assert_match "Esse sim já está valendo", accept_sync(expect: nil).body
  end

  test "nobody gives it for him, and no agent alone takes it back" do
    [ [ :agent, nil ], [ :unattended, nil ], [ :agent, "aprovo" ] ].each do |who, quote|
      assert_raises(Brain::Error::ForbiddenPresence, Brain::Error::GateRequired, "#{who} #{quote}") { acting_as(who) { Current.set(via: "mcp", quote:) { command("opportunity_drive.sync").call({}) } } }
    end
    assert_empty Approval.standing

    acting_as(:owner) do
      payload = Brain::Extensions::Drive.standing_payload("opportunity_drive")
      assert_raises(Brain::Extensions::Refused, "outside its own command, which shows it") { Brain::Extensions::Drive.let("opportunity_drive", payload:, params: {}) }
    end
    assert_empty Approval.standing

    let_sync
    %i[ agent unattended ].each { |who| assert_raises(Brain::Error::ForbiddenPresence, Brain::Error::GateRequired) { acting_as(who) { command("opportunity_drive.sync_stop").call({}) } } }
    assert_equal "on", state
  end

  test "makes the ones that are missing, each looked at before and after, on the register, in Atividade, and with its Desfazer" do
    let_sync
    assert_equal [ "done", "2 pastas de oportunidade criadas no Drive." ], round
    assert_equal %w[ OPP-0091 OPP-0092 ], names.map { it.first(8) }
    assert_equal [ LOOKS, MAKES, LOOKS ] * 2, turns.map { it[:allowed].sort }
    assert(turns.none? { it[:asked].key?("round") }, "the agent is handed no more than for one of his own")

    rows = EgressEntry.door_runs.to_a
    assert_equal [ [ "unattended", Approval.standing.sole.id ] ], rows.map { [ it.presence, it.approval_id ] }.uniq
    assert_equal [ 6, 2 ], [ rows.size, rows.map(&:payload_digest).uniq.size ], "each send is its own row"
    assert_equal [ [ "unattended", "sistema" ] ], Doors::Attempt.all.map { [ it.presence, it.events.sole.prov ] }.uniq

    made = Event.where(action: "door_setting_folder_made").order(:id)
    assert_equal [ [ "OPP-0091", "unattended", @round.code ], [ "OPP-0092", "unattended", @round.code ] ], made.map { [ it.particulars["code"], it.presence, it.source ] }
    get dev_session_path
    get activity_path
    assert_select "[data-activity-what]", text: /Criou no Drive a pasta de OPP-0091, com o sim que você deixou valendo/
    get "/portfolio/pastas"
    assert_select "[data-folder=OPP-0091] [data-command=drive-folder-remove]"
    assert_select "[data-folder-state=there]", 2

    turns.clear
    assert_equal NONE, round
    assert_empty turns, "with nothing missing no agent is asked"
    yes = Approval.standing.sole
    assert_predicate Doors::Folder::StandingYes.of(drive_door), :in_force?, "its sends do not spend it"
    assert_includes Approval.active, yes
    acting_as(:owner) { yes.events.where(action: "approval_granted").sole.undo }
    assert_equal "ended", state, "and after them Atividade's Desfazer still takes it back"
  end

  test "no more than five in a round, and what was left says so and comes in the next, the ones never tried first" do
    more 5
    let_sync
    assert_equal [ "done", "5 pastas de oportunidade criadas no Drive. Faltam 2, que ficam para a próxima rodada." ], round
    assert_equal [ "done", "2 pastas de oportunidade criadas no Drive." ], round
    assert_equal 7, folders.size
  end

  test "one that ended gets none, and one that ends on the way does not either" do
    opportunity("OPP-0091").update_columns(status: "descartada")
    let_sync
    after_a_look { opportunity("OPP-0092").update_columns(status: "entregue") }
    assert_equal "failure", round.first
    assert_empty folders
    assert_equal NONE, round
  end

  test "a folder that was there is used, and not said to be made" do
    put "opp-91 encomendas"
    let_sync
    assert_equal [ "done", "1 pasta de oportunidade criada no Drive. 1 já estava lá, e o Brain usa essa." ], round
    assert_equal 2, folders.size
    assert_equal [ "OPP-0092" ], Event.where(action: "door_setting_folder_made").map { it.particulars["code"] }
  end

  test "never again one he deleted, moved, renamed or undid, nor in another root" do
    { "deleted" => ->(id) { drive.delete(id) }, "in the trash" => ->(id) { drive[id]["trashed"] = true }, "moved" => ->(id) { drive[id]["parent"] = "outra-pasta-da-padaria" }, "renamed" => ->(id) { drive[id]["name"] = "Natal" } }.each do |how, change|
      reset_door
      let_sync
      assert_equal 2, made_by { round }, how
      change.call(folders.keys.first)
      turns.clear
      assert_equal NONE, round, how
      # He asks for a look, and so Brain knows it is gone: still none by itself.
      make("OPP-0091") if how == "moved"
      assert_equal NONE, round, how
    end

    reset_door
    let_sync
    round
    remove "OPP-0091"
    assert_equal [ "OPP-0092" ], names.map { it.first(8) }
    assert_equal NONE, round
    acting_as(:owner) { drive_door.set_root("outra-pasta-da-padaria") }
    drive["outra-pasta-da-padaria"] = { "name" => "Outra", "parent" => "meu-drive-demo", "trashed" => false }
    let_sync
    assert_equal NONE, round, "in another root, what he had is his to ask for"
  end

  test "one folder nobody knows the end of stops the rest, asks him once, and holds the rounds until he settles it" do
    let_sync
    self.dies, self.late = :after, true
    assert_equal [ "ask", "Nenhuma pasta criada. O Brain não sabe se a pasta de OPP-0091 foi criada, e perguntou a você em Revisão. Falta 1, que fica para a próxima rodada." ], round
    assert_equal 1, folders.size
    question = asked.pending.sole
    assert_match(/a pasta de OPP-0091 no Drive, e não sabe se ela foi criada/, question.text)
    assert_equal [ [ "OPP-0091" ], "sistema" ], [ question.context, question.prov ]

    self.dies = self.late = nil
    get dev_session_path
    get "/portfolio/pastas"
    assert_select "[data-folders-sync=on] [data-folders-sync-held]", /não sabe se a pasta de OPP-0091 foi criada/
    assert_select "[data-folder-next]", 0
    acting_as(:owner) { question.respond(answer: "entendi") }
    turns.clear
    2.times { assert_equal [ "skipped", "O Brain ainda não sabe se uma pasta que pediu foi criada, e não pede outra até você resolver essa, em Pastas no Drive." ], round }
    assert_empty turns
    assert_equal 1, asked.count, "once, whatever he answered"

    make "OPP-0091"
    assert_equal 1, folders.size, "the look of his yes finds it"
    assert_equal [ "done", "1 pasta de oportunidade criada no Drive." ], round
    assert_equal 2, folders.size
  end

  test "a round that was cut after the write makes no second folder, and the next one asks him" do
    let_sync
    cut_at_the_write
    assert_raises(Interrupt) { round }
    assert_equal 1, folders.size
    assert_empty asked

    turns.clear
    assert_equal "skipped", round.first
    assert_empty turns
    assert_match "OPP-0091", asked.pending.sole.text
    assert_equal 1, folders.size

    make "OPP-0091"
    assert_equal [ "done", "1 pasta de oportunidade criada no Drive." ], round, "what the cut left behind holds nothing up"
    assert_equal 2, folders.size
  end

  test "a round cut before its send began leaves nothing that holds the next" do
    let_sync
    Run.class_eval { alias_method :really_execute_now, :execute_now; def execute_now = raise(Interrupt) }
    assert_raises(Interrupt) { round }
    Run.class_eval { alias_method :execute_now, :really_execute_now }
    assert_predicate sends.sole, :interrupted?
    assert_equal [ "done", "2 pastas de oportunidade criadas no Drive." ], round
  ensure
    Run.class_eval { alias_method :execute_now, :really_execute_now; remove_method :really_execute_now }
  end

  test "a send of a round taken up later only looks: it writes in its round or not at all" do
    let_sync
    self.dies = :before
    round
    send = sends.first
    self.dies = nil
    turns.clear
    acting_as(:owner) { send.retry }
    send.reload.execute_now
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }, "it had begun, so it looks"
    assert_empty folders

    reset_door
    let_sync
    self.bends = ->(document, asked) { asked.key?("act") ? document : document.merge(status: "falhou") }
    with_connectors_alone { assert_equal "failure", round.first }
    self.bends = nil
    turns.clear
    acting_as(:owner) { sends.last.retry }
    sends.last.execute_now
    assert_match "era de uma rodada do Auto-sync que já acabou", sends.last.steps.sole.message
    assert_empty turns
    with_connectors_alone { assert_equal [ "done", "2 pastas de oportunidade criadas no Drive." ], round }
  end

  test "a look that says nothing stops the round, and the next begins by another" do
    let_sync
    self.bends = ->(document, asked) { asked["code"] == "OPP-0091" ? document.merge(status: "falhou") : document }
    with_connectors_alone do
      assert_equal [ "failure", "Nenhuma pasta criada. Parou em OPP-0091: O agente não disse como o seu Drive está. Falta 1, que fica para a próxima rodada." ], round
      assert_empty folders
      assert_equal "failure", round.first
    end
    assert_equal [ "OPP-0092" ], names.map { it.first(8) }, "one that never ends well does not hold the rest"
  end

  test "it ends for good with what it rests on, though that comes back, and he is told why" do
    { "root" => -> { drive_door.set_root("outra-pasta-da-padaria"); drive_door.set_root(ROOT) }, "door" => -> { drive_door.turn_off; drive_door.turn_on },
      "extension" => -> { extensions(:opportunity_drive).turn_off; Extension.turn_on("opportunity_drive") },
      "agent" => -> { agent.track_event(:disconnected, particulars: { agent: agent.name }); agent.track_event(:connected, particulars: { agent: agent.name }) },
      "restored" => -> { Current.set(presence: "system") { Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", prov: "sistema", occurred_on: Current.today, presence: "system", actor_kind: "system", particulars: {}) } },
      "withdrawn" => -> { Current.set(via: "ui") { command("opportunity_drive.sync_stop").call({}) } } }.each do |why, change|
      let_sync
      acting_as(:owner, &change)
      assert_equal ENDED, round, why
      assert_equal [ "ended", why ], OpportunityDrive::Sync.new.then { [ it.state, it.why ] }
      get "/portfolio/pastas"
      assert_select "[data-folders-sync=ended]", /não vale mais, e o Auto-sync não cria pasta nenhuma/
      assert_select "[data-folders-sync=ended] [data-folders-sync-ended=#{why}]"
      assert_select ".translation_missing", 0
      assert_select "[data-command=drive-sync]", 1, why
    end
    assert_empty turns

    let_sync
    acting_as(:owner) { Approval.standing.last.events.where(action: "approval_granted").sole.undo }
    assert_equal ENDED, round, "Atividade's Desfazer of the yes"

    let_sync
    drive_door.update_columns(declaration_fingerprint: "0" * 64)
    assert_equal "skipped", round.first
    drive_door.update_columns(declaration_fingerprint: drive_door.fingerprint)
    assert_equal "on", state, "the door's own consent waited, and what he let go is the same"
    agent.update_columns(%i[ mcp_registered cli_installed skill_installed hook_installed ].index_with(false))
    assert_equal [ "ended", "terms" ], OpportunityDrive::Sync.new.then { [ it.state, it.why ] }
    assert_equal ENDED, round
    assert_empty folders
  end

  test "taken back while a round works, nothing more is written, before the write or before the next folder" do
    let_sync
    after_a_look { Approval.standing.last.withdraw }
    assert_equal [ "warning", "Nenhuma pasta criada. Parou antes do fim: o sim foi retirado, a rodada ou o pedido foi cancelado, ou outro pedido entrou na frente. Falta 1, que fica para a próxima rodada." ], round
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
    assert_empty folders

    let_sync
    looks = 0
    self.bends = ->(document, asked) { document.tap { acting_as(:owner) { Approval.standing.last.withdraw } if !asked.key?("act") && (looks += 1) == 2 } }
    assert_equal "warning", round.first
    assert_equal 1, folders.size
  end

  test "a round he cancels makes no other, and a send of his goes first" do
    let_sync
    looks = 0
    self.bends = ->(document, asked) { document.tap { @round.update_columns(status: "cancelado") if !asked.key?("act") && (looks += 1) == 2 } }
    assert_match "1 pasta de oportunidade criada no Drive. Parou antes do fim", round.last
    assert_equal 1, folders.size

    reset_door
    let_sync
    after_a_look { sends.last.cancel }
    state, words = round
    assert_equal "warning", state, "a send he cancels stops the round too"
    assert_match(/\A1 pasta de oportunidade criada no Drive\. Parou antes do fim/, words)
    assert_equal 1, folders.size

    self.bends = nil
    ask "make", "OPP-0092"
    accept run: false
    turns.clear
    assert_equal [ "skipped", "Um pedido ao seu Drive está em andamento. Espere ele terminar e veja como acabou." ], round
    assert_empty turns
  end

  test "while a round is at one, his own press waits, and one of his that came first ends the round's turn" do
    let_sync
    pressed = nil
    after_a_look do
      other = ExtensionCommand.served.find { it.name == "opportunity_drive.make" }
      pressed = assert_raises(Brain::Error::Validation) { Current.set(via: "ui") { other.call("code" => "OPP-0092") } }
    end
    assert_equal "done", round.first
    assert_match "Um pedido ao seu Drive está em andamento", pressed.message
    assert_equal 2, folders.size

    reset_door
    let_sync
    run = Run.create!(kind: "auto_sync", status: "rodando", presence: "owner", actor_kind: "owner")
    asked_for = 0
    listed = lambda do
      # The fourth time is between the last look at who works and the start.
      acting_as(:owner) { Current.set(via: "ui", run: nil) { command("opportunity_drive.make").call("code" => "OPP-0092") } } if (asked_for += 1) == 4
      [ { code: "OPP-0091", title: "Encomendas" } ]
    end
    making = ->(record) { Brain::Extensions::Drive.making("opportunity_drive", **record) }
    round = Doors::Folder::Round.new(run, drive_door, command: "opportunity_drive.make", listed:, making:)
    ended = assert_raises(Run::Warning) { acting_as(:unattended) { Current.set(actor_kind: nil, run:) { round.make } } }
    assert_match "outro pedido entrou na frente", ended.message
    assert_equal [ "OPP-0092" ], sends.map { it.arguments["payload"]["code"] }
    assert_empty folders
  end

  test "what a yes of his would have to be told first never goes by itself" do
    put_in_a_root_of_before "OPP-0091"
    let_sync
    assert_equal [ "OPP-0092" ], acting_as(:system) { OpportunityDrive::Sync.new.missing }

    reset_door
    opportunity("OPP-0091").update_columns(created_at: 2.days.ago)
    opportunity("OPP-0092").update_columns(created_at: 2.days.ago)
    Current.set(presence: "system") { Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", prov: "sistema", occurred_on: Current.today, presence: "system", actor_kind: "system", particulars: { at: "27/12/2026 10:00" }) }
    let_sync
    assert_equal NONE, round, "a Brain back from a copy may not know a folder"
  end

  test "the runner takes under it a folder of a round, within its terms, from nobody present, and nothing else" do
    let_sync
    yes = Approval.standing.sole
    good = { "kind" => "drive_folder", "act" => "make", "agent" => "claude-code", "root" => ROOT, "code" => "OPP-0091", "name" => "OPP-0091: x", "round" => "run-1" }
    go = ->(payload, who = :unattended) { acting_as(who) { Doors::AgentRun.standing("opportunity_drive", payload:, approval: yes, look: true) } }

    { "no round" => good.except("round"), "another root" => good.merge("root" => "outra-pasta-da-padaria"), "another agent" => good.merge("agent" => "codex") }.each { |what, payload| assert_raises(Brain::Error::GateRequired, what) { go.(payload) } }
    { "the trash" => good.merge("act" => "trash", "folder" => "pasta-da-encomenda-demo"), "a doubt" => good.merge("unsure" => true), "a warning" => good.merge("restored" => "27/12/2026 10:00"), "a folder known" => good.merge("folder" => "pasta-da-encomenda-demo") }.each do |what, payload|
      assert_raises(Brain::Error::Validation, what) { go.(payload) }
    end
    # Nor any act of a closing (P6-06f), as it is or as if a round had asked for it.
    closing = good.except("name", "round").merge("folder" => "pasta-da-encomenda-demo", "moved" => 7)
    { "list" => {}, "close" => { "name" => "OPP-0091: x", "items" => [], "made" => [] }, "done" => { "things" => [ "pasta-da-encomenda-demo" ] }, "reopen" => { "things" => [ "pasta-da-encomenda-demo" ] } }.each do |act, more|
      payload = closing.merge("act" => act, **more)
      assert_raises(Brain::Error::GateRequired, act) { go.(payload) }
      assert_raises(Brain::Error::Validation, act) { go.(payload.merge("round" => "run-1")) }
    end
    %i[ owner agent system ].each { |who| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { go.(good, who) } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Doors::AgentRun.call("opportunity_drive", payload: good, approval: yes) } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:owner) { Doors::AgentRun.call("opportunity_drive", payload: good, approval: yes) } }
    assert_empty turns
    assert_equal "ok", go.(good).status
  end

  test "skipped with the extension off, the door shut or no agent, and with nobody asked" do
    let_sync
    acting_as(:owner) { extensions(:opportunity_drive).turn_off }
    assert_equal [ "skipped", "extensão Pastas no Drive desligada: nenhuma pasta para criar no Drive" ], round
    assert_empty turns
  end

  test "the page says what stands, offers the one thing to press, and marks what the next round takes" do
    get dev_session_path
    get "/portfolio/pastas"
    assert_select "[data-folders-sync=none]", /Cada pasta espera o seu sim/
    assert_select "[data-folders-sync=none] [data-command=drive-sync][aria-keyshortcuts=a]", text: /Deixar o Auto-sync criar/
    assert_select "[data-folder-next]", 0

    let_sync
    with_connectors_alone { get "/portfolio/pastas" }
    assert_select "[data-folders-sync=on]", %r{Desde \d\d/\d\d, \d\d:\d\d, o Auto-sync cria sozinho}
    assert_select "[data-folders-sync=on] [data-command=drive-sync-stop][aria-keyshortcuts=x]", text: /Parar/
    assert_select "[data-command=drive-sync]", 0
    assert_select "[data-folders-sync-next]", /Faltam 2, e ele cria até 5 por rodada\. O Auto-sync está desligado/m
    assert_select "[data-folder-next]", 2
    assert_select "[data-command=drive-folder-make]", 2, "each may still have his yes now"

    post "/opportunity_drive/sync_stop", headers: PAGE
    assert_equal "ended", state
  end

  test "while a round has no connector, neither the page nor the sheet of his yes promises a folder made by the next one" do
    not_yet = /numa rodada do Auto-sync, o Brain ainda não libera o conector do Google para o agente/
    get dev_session_path
    get "/portfolio/pastas"
    assert_select "[data-folders-sync=none] [data-folders-sync-not-yet]", not_yet

    ask_for_sync
    assert_match not_yet, response.body
    accept_sync
    follow_redirect!
    assert_match "o seu sim está valendo", response.body
    assert_no_match(/próxima rodada|cria sozinho/, response.body)
    assert_select "[data-folders-sync=on] [data-folders-sync-not-yet]", not_yet
    assert_select "[data-folders-sync-next], [data-folder-next]", 0

    with_connectors_alone do
      assert_no_match not_yet, Doors::Folder::StandingYes::Sheet.new(Doors::Folder::StandingYes.payload(drive_door)).lines.join
      get "/portfolio/pastas"
      assert_select "[data-folders-sync-not-yet]", 0
    end
  end

  # The door says it where he consents to it and where he reads of it: Portas, Privacidade, the gate and the extension's page draw `purpose`.
  test "the door says that a round may not make the folders yet, until it can" do
    not_yet = /ainda não libera o conector do Google para o agente, e as pastas que faltam podem não ser criadas sozinhas/
    get dev_session_path

    get settings_doors_path(porta: "opportunity_drive")
    assert_select "[data-door-detail=opportunity_drive]", not_yet
    with_connectors_alone do
      get settings_doors_path(porta: "opportunity_drive")
      assert_select "[data-door-detail=opportunity_drive]", /às que o Auto-sync cria/
      assert_no_match not_yet, response.body
    end
  end

  test "the overview of Portas says what goes alone, while it does" do
    said = -> { Configurations::Overview.new.lines.find { it.setting.key == "doors" }.summary }
    assert_match "cada envio passa por você", said.call

    let_sync
    assert_match "o que você deixou valendo pode ainda não ir sozinho", said.call
    with_connectors_alone { assert_match "o que você deixou valendo vai sozinho", said.call }
    acting_as(:owner) { DoorSetting.new(door: "backup").turn_on }
    assert_match "o backup roda sozinho, e o que você deixou valendo pode ainda não ir", said.call
    with_connectors_alone { assert_match "o backup e o que você deixou valendo vão sozinhos", said.call }

    acting_as(:owner) { drive_door.turn_off }
    assert_match "o backup roda sozinho", said.call
  end

  test "a stop does not stop the look at what was already written, and a folder he will find is known" do
    { "Parar" => -> { Current.set(via: "ui") { command("opportunity_drive.sync_stop").call({}) } }, "another root" => -> { drive_door.set_root("outra-pasta-da-padaria") } }.each do |how, change|
      reset_door
      let_sync
      change = change.dup
      self.bends = ->(document, asked) { document.tap { acting_as(:owner, &change).then { self.bends = nil } if asked.key?("act") } }
      turns.clear
      before = made_lines.size
      assert_equal "warning", round.first, how
      assert_equal [ LOOKS, MAKES, LOOKS ], turns.map { it[:allowed].sort }, "#{how}: one look more, and no other write"
      assert_equal 1, folders.size
      assert_equal 1, made_lines.size - before, "#{how}: it has its line"
      assert_empty asked.pending, "#{how}: and nothing to ask him"
      assert_equal "ended", state
    end
  end

  test "only the look at its own write goes under a yes that ended" do
    let_sync
    yes = Approval.standing.sole
    round
    acting_as(:owner) { yes.withdraw }
    written = sends.first.arguments["payload"]
    go = ->(payload, approval: yes, look: true) { acting_as(:unattended) { Doors::AgentRun.standing("opportunity_drive", payload:, approval:, look:) } }

    assert_raises(Brain::Error::GateRequired, "another write") { go.(written, look: false) }
    assert_raises(Brain::Error::GateRequired, "a look at what it never wrote") { go.(written.merge("code" => "OPP-0099", "name" => "OPP-0099: x")) }
    let_sync
    assert_raises(Brain::Error::GateRequired, "a yes that wrote nothing") { go.(written.merge("root" => "outra-pasta-da-padaria"), approval: Approval.standing.last) }
    make "OPP-0091"
    his = sends.last
    assert_raises(Brain::Error::GateRequired, "a yes of his to one folder") { go.(his.arguments["payload"].merge("round" => "run-1").except("folder"), approval: Approval.find(his.arguments["approval"])) }
    more 1
    make Opportunities::Opportunity.order(:id).last.code
    his = sends.last
    assert Doors::Folder::Sending.began?(Approval.find(his.arguments["approval"]), his.arguments["payload"])
    assert_raises(Brain::Error::GateRequired, "nor the look at what he had made himself") { go.(his.arguments["payload"], approval: Approval.find(his.arguments["approval"])) }
    assert_equal "ok", go.(written).status
  end

  test "a declaration, or an agent, that changes and comes back ends it for good, once a round or the schedule looked" do
    { "the schedule" => -> { AutoSync::TickJob.perform_now }, "a round" => -> { assert_equal ENDED, round } }.each do |who, looks|
      let_sync
      yes = Approval.standing.last
      kept = yes.payload_digest
      # As if what the door declares were another now, and then the one of before again.
      Approval.where(id: yes.id).update_all(payload_digest: "1" * 64)
      looks.call
      Approval.where(id: yes.id).update_all(payload_digest: kept)
      assert_equal [ "ended", "terms" ], OpportunityDrive::Sync.new.then { [ it.state, it.why ] }, who
      assert_equal ENDED, round
      assert_equal 1, drive_door.events.where(action: "door_setting_folders_ended").where(id: yes.events.minimum(:id)..).count, "#{who}: said once"
    end
    get activity_path
    assert_select "[data-activity-what]", text: /Deixou de criar pastas no Drive/

    let_sync
    AutoSync::TickJob.perform_now
    assert_equal "on", state, "one that stands is left alone"
    acting_as(:owner) { Approval.standing.last.withdraw }
    AutoSync::TickJob.perform_now
    assert_equal 2, drive_door.events.where(action: "door_setting_folders_ended").count, "nor is one he took back"
  end

  test "an end that has its own line gets no second one, however often it is looked at, nor does one he took back after it" do
    written = -> { drive_door.events.where(action: "door_setting_folders_ended").count }
    let_sync
    acting_as(:owner) { drive_door.set_root("outra-pasta-da-padaria") }
    2.times { Doors::Folder::StandingYes.record_ends }
    assert_equal 0, written.call, "the change of the folder says it"

    let_sync
    Approval.standing.last.then { |last| acting_as(:owner) { last.withdraw } }
    # As if what the door declares were another now.
    Approval.where(id: Approval.standing.last.id).update_all(payload_digest: "1" * 64)
    Doors::Folder::StandingYes.record_ends
    assert_equal 0, written.call, "the one before it was never taken back, and he took back the last"
  end

  test "the page that asks for his consent again says that this yes ended with the declaration too, only when it did" do
    drive_door.update!(declaration_fingerprint: "stale" * 8)
    get dev_session_path
    get settings_doors_path(porta: "opportunity_drive")
    assert_select "p[data-door-consent=changed]"
    assert_select "[data-door-standing]", 0

    drive_door.update!(declaration_fingerprint: drive_door.fingerprint)
    let_sync
    Approval.where(id: Approval.standing.last.id).update_all(payload_digest: "1" * 64)
    drive_door.update!(declaration_fingerprint: "stale" * 8)
    get settings_doors_path(porta: "opportunity_drive")
    assert_select "[data-door-standing=ended]", /Auto-sync por esta porta também acabou/
  end

  test "an agent the doors could choose before his, coming and going, ends it" do
    let_sync
    other = agent.dup.tap { it.assign_attributes(id: agent.id - 1, slug: "outro-agente-demo", **%i[ mcp_registered cli_installed skill_installed hook_installed ].index_with(false)) }
    other.save!(validate: false)
    acting_as(:owner) { %i[ connected disconnected ].each { |act| other.track_event(act, particulars: { agent: other.name }) } }
    assert_equal [ "ended", "agent" ], OpportunityDrive::Sync.new.then { [ it.state, it.why ] }
  end

  test "taken back and given again while a round looks, that round writes nothing under the new one" do
    let_sync
    after_a_look do
      Approval.standing.last.withdraw
      Current.set(run: nil, via: "ui") { drive_door.let_folders(Brain::Extensions::Drive.standing_payload("opportunity_drive")) }
    end
    assert_equal "warning", round.first
    assert_equal [ LOOKS ], turns.map { it[:allowed].sort }
    assert_empty folders
    assert_equal "on", state
    assert_equal [ "done", "2 pastas de oportunidade criadas no Drive." ], round
  end

  test "each look asks for the folder of its own send, and not for the one another made under the same yes" do
    let_sync
    round
    looked = turns.reject { it[:asked].key?("act") }.map { it[:asked].slice("code", "folder") }
    first, second = folders.keys
    assert_equal [ { "code" => "OPP-0091" }, { "code" => "OPP-0091", "folder" => first }, { "code" => "OPP-0092" }, { "code" => "OPP-0092", "folder" => second } ], looked
  end

  test "none goes by itself after an import from Brain 2, which may have known a folder" do
    let_sync
    Run.create!(kind: Brain2::Import::KIND, status: Run::STATUSES[:succeeded], arguments: { report: { "counts" => {} } }, presence: "owner", actor_kind: "owner")
    assert_equal NONE, round
    assert_empty turns
  end

  test "a round cut between the look and the line leaves it to the next, which writes it once" do
    let_sync
    without_lines { assert_raises(Interrupt) { round } }
    cut = @round.code
    assert_equal [ 1, 0 ], [ folders.size, made_lines.size ]
    # Whatever became of it since: he moved it.
    drive[folders.keys.sole]["parent"] = "outra-pasta-da-padaria"

    assert_equal [ "done", "1 pasta de oportunidade criada no Drive." ], round
    assert_equal [ [ "OPP-0091", cut ], [ "OPP-0092", @round.code ] ], made_lines
    round
    assert_equal 2, made_lines.size
  end

  test "Início counts what a round made, and the day's list has it, with what it rests on" do
    get dev_session_path
    get "/"
    assert_select "[data-done-alone='0']", /O agente não fez nada sozinho hoje/
    let_sync
    round
    get "/"
    assert_select "[data-done-alone='2']", /fez 2 coisas sozinho hoje/
    get activity_done_alone_path
    assert_select "tr[data-done-alone]", 2
    assert_select "tr[data-done-alone] [data-evidence]", text: "o que você deixou o Auto-sync fazer", count: 2
    assert_no_broken_text
  end

  test "each line of a folder a round made offers its Desfazer, which leads to the act that asks his yes, and never says there is none" do
    get dev_session_path
    let_sync
    round
    day, drawer = lines(activity_done_alone_path), lines(activity_path)
    assert_equal [ [ "Desfazer", "/portfolio/pastas/OPP-0091" ], [ "Desfazer", "/portfolio/pastas/OPP-0092" ] ], day.sort
    assert_equal day.sort, drawer.select { |said,| said == "Desfazer" }.sort
    get day.first.last
    assert_select "button[data-command=drive-folder-remove]", text: /Desfazer/, count: 1

    # Taken back there, the line says so, and Início and the page count what is left.
    remove "OPP-0091"
    get activity_done_alone_path
    assert_select "tr[data-done-alone] [data-undone]", text: "desfeito", count: 1
    assert_select "p", text: /2 ações · 1 em vigor/
    get "/"
    assert_select "[data-done-alone='1']", /fez 1 coisa sozinho hoje · ver e desfazer/

    # He takes it out of Drive's trash, and his press sees it there: it is his to undo again.
    drive.each_value { it["trashed"] = false }
    make "OPP-0091"
    assert_equal day.sort, lines(activity_done_alone_path).sort

    # Made again by his own press, the round's is still taken back.
    remove "OPP-0091"
    drive.delete_if { |_, folder| folder["trashed"] }
    make "OPP-0091"
    assert_equal [ [ "Desfazer", "/portfolio/pastas/OPP-0092" ] ], lines(activity_done_alone_path)
    assert_select "[data-undone]", 1
  end

  test "a line whose folder is his now, or whose page cannot act, says where to see it, and what else asked for a yes too" do
    get dev_session_path
    let_sync
    round
    acting_as(:owner) { Extension.find_by!(name: "opportunity_drive").turn_off }
    assert_equal [ [ "Pastas no Drive diz como a pasta está agora", "/portfolio/pastas" ] ] * 2, lines(activity_done_alone_path)

    acting_as(:owner) { Extension.find_by!(name: "opportunity_drive").turn_on }
    folders.each_value { it["parent"] = "outra-pasta-da-padaria" }
    remove "OPP-0091"
    assert_includes lines(activity_done_alone_path), [ "Pastas no Drive diz como a pasta está agora", "/portfolio/pastas" ]

    said = lines(activity_path).map(&:first)
    assert_includes said, "Pastas no Drive cria a pasta de novo, com outro sim; a que saiu fica 30 dias na lixeira do Drive"
    assert_includes said, "Pastas no Drive diz se esse sim ainda vale e, enquanto vale, tem o Parar"
    assert_select "tr", text: /Pastas no Drive|no Drive a pasta/ do |rows|
      assert_empty rows.map { it.text.squish }.grep(/Não se desfaz: (o Drive|Pastas)/)
    end

    # In another root, what a round made in the one before is no longer the page's to take back.
    acting_as(:owner) { drive_door.set_root("outra-pasta-da-padaria") }
    assert_equal [ "Pastas no Drive diz como a pasta está agora" ], lines(activity_done_alone_path).map(&:first).uniq
  end

  test "a line never offers to take back another folder than the one its round made" do
    get dev_session_path
    let_sync
    round
    # With a second one there nobody knows which is which. He deletes both, and his own press makes another.
    put "OPP-0091: outra"
    make "OPP-0091"
    folders.each_value { it["trashed"] = true if it["name"].start_with?("OPP-0091") }
    make "OPP-0091"
    get "/portfolio/pastas/OPP-0091"
    assert_select "button[data-command=drive-folder-remove]", 1
    assert_equal [ [ "Desfazer", "/portfolio/pastas/OPP-0092" ], [ "Pastas no Drive diz como a pasta está agora", "/portfolio/pastas" ] ], lines(activity_done_alone_path).sort
  end

  test "reads what each line offers in as many queries however many folders the rounds made" do
    get dev_session_path
    let_sync
    round
    get activity_done_alone_path
    two = queries_in { get activity_done_alone_path }
    more 5
    round
    get activity_done_alone_path
    assert_select "[data-undo-elsewhere=undo]", 7
    assert_equal two, queries_in { get activity_done_alone_path }
  end

  test "the line a cut round left is written once though the yes ended meanwhile" do
    let_sync
    without_lines { assert_raises(Interrupt) { round } }
    cut = @round.code
    acting_as(:owner) { Approval.standing.last.withdraw }
    assert_empty made_lines

    assert_equal ENDED, round
    assert_equal [ [ "OPP-0091", cut ] ], made_lines
    round
    assert_equal 1, made_lines.size
  end

  private
    # What the page's lines offer, and where it leads.
    def lines(path)
      get path
      css_select("[data-undo-elsewhere=undo], [data-undo-elsewhere=told] a").map { [ it.text.squish, it["href"] ] }
    end

    def without_lines
      DoorSetting.class_eval { alias_method :really_record_folder_made, :record_folder_made; def record_folder_made(...) = raise(Interrupt) }
      yield
    ensure
      DoorSetting.class_eval { alias_method :record_folder_made, :really_record_folder_made; remove_method :really_record_folder_made }
    end

    def state = acting_as(:owner) { OpportunityDrive::Sync.new.state }
    def names = folders.values.pluck("name").sort
    def sends = Run.where(kind: "folder_send").order(:id)
    def asked = Question.where("text LIKE '%no Drive, e não sabe%'")
    def agent = Harness.find_by!(slug: "claude-code")
    def command(name) = ExtensionCommand.served.find { it.name == name }
    def made_lines = Event.where(action: "door_setting_folder_made").order(:id).map { [ it.particulars["code"], it.source ] }
    def opportunity(code) = Opportunities::Opportunity.find_by!(code:)
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    def ask_for_sync
      get dev_session_path
      post "/opportunity_drive/sync", headers: PAGE
    end

    def accept_sync(expect: :see_other)
      post "/opportunity_drive/sync", params: { gate: { ticket: } }, headers: PAGE
      assert_response expect if expect
      response
    end

    def let_sync
      ask_for_sync
      accept_sync
    end

    def ask(act, code)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code: }).dup, headers: PAGE
      @act = act
    end

    def accept(run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      sends.last.execute_now if run
    end

    def make(code) = ask("make", code) && accept
    def remove(code) = ask("remove", code) && accept

    def more(count) = acting_as(:owner) { count.times { Opportunities::Opportunity.add(title: "Forno #{it}", area: "producao") } }

    def made_by = folders.size.then { |before| yield && folders.size - before }

    # As if the door never had to do with any of them.
    def reset_door
      drive.replace(ROOT => drive[ROOT])
      Doors::Attempt.connection.disable_referential_integrity do
        Doors::Attempt.where(door: "opportunity_drive").delete_all
        EgressEntry.door_runs.delete_all
        Run::Step.where(run: sends).delete_all
        sends.delete_all
        asked.delete_all
      end
      acting_as(:owner) { drive_door.set_root(ROOT) } if drive_door.root != ROOT
      Approval.standing.update_all(withdrawn_at: Time.current)
      self.dies = self.late = self.bends = nil
    end

    # Does it, as him, as the first look answers.
    def after_a_look(&does)
      self.bends = ->(document, asked) { document.tap { does = acting_as(:owner, &does) && nil if does && !asked.key?("act") } }
    end

    # Brain stops as the agent that writes answers.
    def cut_at_the_write
      calendar = @harness_machine.answer
      @harness_machine.answer = lambda do |call|
        calendar.call(call).tap do
          if call.argv.any? { it.end_with?("__create_file") }
            @harness_machine.answer = calendar
            raise Interrupt
          end
        end
      end
    end

    # One Brain made in a root he left.
    def put_in_a_root_of_before(code)
      acting_as(:owner) { drive_door.set_root("outra-pasta-da-padaria") }
      drive["outra-pasta-da-padaria"] = { "name" => "Outra", "parent" => "meu-drive-demo", "trashed" => false }
      make code
      acting_as(:owner) { drive_door.set_root(ROOT) }
    end
end
