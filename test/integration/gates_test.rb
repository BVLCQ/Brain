require "test_helper"

# The gates in the UI (P3-04; spec/04 §5, D-04, D-06, ADR-0003): every gated command is refused without its gate and
# accepted with it, for every presence. The four gates that act on the demo's records are tried on the test's own
# commands (GateFixtures); typed consent on the real command that asks it. A gated command of the catalog has its row in
# CATALOG below, which a test keeps equal to the catalog, so a Phase 3 task that adds one adds its request test here.
class GatesTest < ActionDispatch::IntegrationTest
  include GateLines, GateFixtures, DropFixtures, CatalogSamples

  setup { let_agents_bring_all(*GATES.values.pluck(:command)) }

  # A Turbo form submit from a page of Brain's, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/tarefas" }.freeze

  # The owner's literal yes an agent relays (Approval::WORDS), and words that are not one.
  YES = "ok"
  NOT_A_YES = "pode fazer, sim"
  REASON = "o forno novo chega antes"

  # A row => its call and whether it happened: one row per gate on the test's own commands, and one per gated command
  # of the catalog on its real route (`real`), with the gate it declares (`gate`; a row named for its gate has that one)
  # and the key its form nests the params under (`scope`, none when flat).
  # `command` names the row's command, and `alone` is the exact refusal an agent alone meets: its command's class at the
  # layer (Autonomy::Policy: a door is `gate_required` there), or the model's own check behind it (an owner act's verb).
  GATES = {
    "confirm" => { command: "fixtures.gate_confirm", alone: "validation", path: "/fixtures/gates/confirm/TASK-0901", body: {},
      done: -> { Task.find_by_code!("TASK-0901").parked? } },
    "exact_payload" => { command: "fixtures.gate_door", alone: "gate_required", path: "/fixtures/gates/door/TASK-0901",
      body: { title: "Conferir o forno a lenha amanhã cedo" }, done: -> { Task.find_by_code!("TASK-0901").title == "Conferir o forno a lenha amanhã cedo" } },
    "structural" => { command: "fixtures.gate_structural", alone: "gate_required", path: "/fixtures/gates/structural/GOAL-91",
      body: { title: "Primeiro ponto sem sustos nem atrasos" }, done: -> { Goal.find_by_code!("GOAL-91").title == "Primeiro ponto sem sustos nem atrasos" } },
    "reason" => { command: "fixtures.gate_reason", alone: "gate_required", path: "/fixtures/gates/reason/TASK-0901", body: {},
      done: -> { Task.find_by_code!("TASK-0901").dropped? } },
    "typed_consent" => { command: "settings.developer_mode_on", alone: "gate_required", path: "/configuracoes/extensoes/modo-desenvolvedor",
      body: {}, done: -> { Preference.current.developer_mode }, real: true },
    "runs.cancel" => { command: "runs.cancel", gate: "confirm", alone: "gate_required", path: "/execucoes/9104/cancelamento", body: {},
      done: -> { Run.find(9104).canceled? }, real: true },
    # Revisão's writes (P3-08). `method` is the row's verb when it is not POST; `provenance` says its command takes an
    # agent's prov and source; `alone` and `unattended` say what an agent alone and an unattended run get when it is not
    # a refusal: `:acts` (a fact, done with no approval) or `:proposes` (a merge with no decider opens a proposal).
    "proposals.accept" => { command: "proposals.accept", gate: "confirm", alone: "gate_required", path: "/revisao/PROP-0902/aceite", body: {}, real: true,
      done: -> { Proposal.find_by!(code: "PROP-0902").accepted? } },
    "proposals.reject" => { command: "proposals.reject", gate: "reason", alone: "gate_required", path: "/revisao/PROP-0902/rejeicao", body: {}, real: true,
      done: -> { Proposal.find_by!(code: "PROP-0902").rejected? } },
    "review.accept_batch" => { command: "review.accept_batch", gate: "confirm", alone: "gate_required", path: "/revisao/aceite-em-lote",
      body: { codes: %w[ PROP-0902 ] }, real: true, done: -> { Proposal.find_by!(code: "PROP-0902").accepted? } },
    "questions.answer" => { command: "questions.answer", gate: "confirm", alone: "gate_required", path: "/revisao/ASK-0901/resposta",
      body: { answer: "caio-demo" }, real: true, done: -> { Question.find_by!(code: "ASK-0901").answer == "caio-demo" } },
    # Responder e retomar (P4-10): the owner answers and the agent's session resumes; an agent alone and Auto-sync never do.
    "questions.resume" => { command: "questions.resume", gate: "confirm", alone: "gate_required", path: "/revisao/ASK-0904/retomada",
      body: { answer: "liberar sempre" }, real: true, provenance: true,
      done: -> { Question.find_by!(code: "ASK-0904").status == "respondida" && Run.where(kind: "question_resume").where("json_extract(arguments, '$.question') = ?", "ASK-0904").exists? } },
    "questions.retract_answer" => { command: "questions.retract_answer", gate: "reason", alone: "gate_required", method: :delete,
      path: "/revisao/ASK-0902/resposta", body: {}, real: true, done: -> { Question.find_by!(code: "ASK-0902").pending? } },
    "questions.drop" => { command: "questions.drop", gate: "reason", path: "/revisao/ASK-0901/descarte", body: {}, real: true, provenance: true,
      alone: :acts, done: -> { Question.find_by!(code: "ASK-0901").status == "descartada" } },
    "actions.merge" => { command: "actions.merge", gate: "confirm", path: "/tarefas/TASK-0904/unificacao", body: { into: "TASK-0902" }, real: true,
      provenance: true, alone: :proposes, done: -> { Task.find_by_code!("TASK-0904").merged? } },
    # Reconstruir (P5-10b): the plan binds the banks as they stand (what each is sent again, the cost the model
    # computed); the run it starts is cancelled after, as the sweep's rule keeps. An agent alone and an unattended
    # run are refused by presence, exactly as the Memória screen's own tests refuse them.
    "memory.rebuild" => { command: "memory.rebuild", gate: "confirm", alone: "gate_required", unattended: "forbidden_presence",
      path: "/configuracoes/memoria/reconstrucao", body: { digest: Memory::Corpus.new.digest }, real: true,
      done: -> {
        ok = Run.exists?(kind: "memory_rebuild")
        Current.set(presence: "owner", actor_kind: "owner", actor_name: "dono (demonstração)") do
          Run.where(kind: "memory_rebuild").find_each { it.cancel unless it.finished? }
        end
        ok
      } },
    # Atualizar (P5-10h): the plan binds the two images and the counts Brain keeps, and the ticket is the owner's
    # dialog's; the run it starts is cancelled after, as the sweep's rule keeps. Where there is nothing to update, the
    # starter refuses before any dialog (MemoryScreenWritesTest): this row's world is one with an update to make.
    "memory.update" => { command: "memory.update", gate: "confirm", alone: "gate_required", unattended: "forbidden_presence",
      path: "/configuracoes/memoria/atualizacao", body: {}, real: true,
      done: -> {
        ok = Run.exists?(kind: "memory_update")
        Current.set(presence: "owner", actor_kind: "owner", actor_name: "dono (demonstração)") do
          Run.where(kind: "memory_update").find_each { it.cancel unless it.finished? }
        end
        ok
      } },
    # The structural gate's real commands (P3-09), each with the scope its form nests the params under and its verb.
    "plan.add_goal" => { command: "plan.add_goal", gate: "structural", alone: "gate_required", scope: :goal, path: "/planejamento",
      body: { title: "Encomendas para festas" }, done: -> { Goal.exists?(title: "Encomendas para festas") }, real: true },
    "plan.revise_goal" => { command: "plan.revise_goal", gate: "structural", alone: "gate_required", scope: :goal, method: :patch,
      path: "/planejamento/GOAL-92", body: { title: "Produtores da região" }, done: -> { Goal.find_by_code!("GOAL-92").title == "Produtores da região" }, real: true },
    "plan.close_goal" => { command: "plan.close_goal", gate: "structural", alone: "gate_required", scope: :goal, path: "/planejamento/GOAL-92/fechamento",
      body: {}, done: -> { Goal.find_by_code!("GOAL-92").status == "finalizado" }, real: true },
    "plan.remove_goal" => { command: "plan.remove_goal", gate: "structural", alone: "gate_required", scope: :goal, method: :delete,
      path: "/planejamento/GOAL-93", body: {}, done: -> { !Goal.exists?(code: "GOAL-93") }, real: true },
    "plan.add_project" => { command: "plan.add_project", gate: "structural", alone: "gate_required", scope: :project, path: "/planejamento/GOAL-92/projetos",
      body: { title: "Feira de produtores" }, done: -> { Project.exists?(title: "Feira de produtores") }, real: true },
    "plan.revise_project" => { command: "plan.revise_project", gate: "structural", alone: "gate_required", scope: :project, method: :patch,
      path: "/planejamento/PROJ-93", body: { title: "Acordos com três produtores" },
      done: -> { Project.find_by_code!("PROJ-93").title == "Acordos com três produtores" }, real: true },
    "plan.close_project" => { command: "plan.close_project", gate: "structural", alone: "gate_required", scope: :project,
      path: "/planejamento/PROJ-93/fechamento", body: {}, done: -> { Project.find_by_code!("PROJ-93").status == "finalizado" }, real: true },
    "plan.remove_project" => { command: "plan.remove_project", gate: "structural", alone: "gate_required", scope: :project, method: :delete,
      path: "/planejamento/PROJ-94", body: {}, done: -> { !Project.exists?(code: "PROJ-94") }, real: true },
    # Records' writes (P3-10). Substituir is a fact behind a reason gate: anyone may act once it has its reason,
    # stating its provenance, and only the owner's voice approves.
    "decisions.supersede" => { command: "decisions.supersede", gate: "reason", path: "/decisoes/DEC-0903/substituicao", body: {}, scope: :supersession,
      real: true, provenance: true, alone: :acts, unattended: :acts, done: -> { Decision.find_by_code!("DEC-0903").superseded? } },
    "people.merge" => { command: "people.merge", gate: "confirm", alone: "gate_required", path: "/pessoas/heitor-demo-2/unificacao",
      body: { into: "heitor-demo" }, scope: :merge, real: true, done: -> { Person.find_by!(slug: "heitor-demo-2").merged_into&.slug == "heitor-demo" } },
    # Portas (P3-13): turning a door on asks the owner's confirm; turning it off is a fact anyone may do.
    "settings.door_on" => { command: "settings.door_on", gate: "confirm", alone: "gate_required", scope: :door_switch, provenance: true,
      path: "/configuracoes/portas/backup/chave", body: {}, done: -> { DoorSetting.find_by(door: "backup")&.enabled == true }, real: true },
    # An export he asked to send to Drive (P6-03d), an agent's yes naming the digest of what he was shown.
    "doors.export_send" => { command: "doors.export_send", gate: "exact_payload", alone: "gate_required", provenance: true, path: "/exportacoes/PUB-0001/envio",
      body: {}, done: -> { Run.exists?(kind: "export_send") }, real: true, approvals: 2 }, # and the door's own, which its run spends
    # Foco's two sends (P6-02e): the plan's blocks to his calendar, one moved since the last send, and those that are there out of it.
    "focus.apply" => { command: "focus.apply", gate: "exact_payload", alone: "gate_required", path: "/focus/apply", body: {}, done: -> { Run.exists?(kind: "calendar_send", status: "na-fila") }, real: true, approvals: 2 },
    "focus.remove" => { command: "focus.remove", gate: "exact_payload", alone: "gate_required", path: "/focus/remove", body: {}, done: -> { Run.exists?(kind: "calendar_send", status: "na-fila") }, real: true, approvals: 2 },
    # An opportunity's folder on his Drive (P6-06a): one to make, and one Brain made to put in the trash.
    "opportunity_drive.make" => { command: "opportunity_drive.make", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/make", body: {}, done: -> { Run.exists?(kind: "folder_send", status: "na-fila") }, real: true, approvals: 2 },
    "opportunity_drive.remove" => { command: "opportunity_drive.remove", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/remove", body: {}, done: -> { Run.exists?(kind: "folder_send", status: "na-fila") }, real: true, approvals: 2 },
    # Its one-pager, the same way (P6-06c).
    "opportunity_drive.page_make" => { command: "opportunity_drive.page_make", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/page_make", body: {}, done: -> { Run.exists?(kind: "page_send", status: "na-fila") }, real: true, approvals: 2 },
    "opportunity_drive.page_remove" => { command: "opportunity_drive.page_remove", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/page_remove", body: {}, done: -> { Run.exists?(kind: "page_send", status: "na-fila") }, real: true, approvals: 2 },
    # And the lines of its Resumo that changed since (P6-06d).
    "opportunity_drive.page_sync" => { command: "opportunity_drive.page_sync", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/page_sync", body: {}, done: -> { Run.exists?(kind: "page_send", status: "na-fila") }, real: true, approvals: 2 },
    # The rows a newer Brain brought (P6-06k).
    "opportunity_drive.page_add_rows" => { command: "opportunity_drive.page_add_rows", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/page_add_rows", body: {}, done: -> { Run.exists?(kind: "page_send", status: "na-fila") }, real: true, approvals: 2 },
    # And a suggestion left in it (P6-06h).
    "opportunity_drive.page_suggest" => { command: "opportunity_drive.page_suggest", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/page_suggest", body: {}, done: -> { Run.exists?(kind: "page_send", status: "na-fila") }, real: true, approvals: 2 },
    # The copy of one of its documents, in the folder's Fontes (P6-06e).
    "opportunity_drive.copy_make" => { command: "opportunity_drive.copy_make", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/copy_make", body: {}, done: -> { Run.exists?(kind: "copy_send", status: "na-fila") }, real: true, approvals: 2 },
    "opportunity_drive.copy_remove" => { command: "opportunity_drive.copy_remove", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/copy_remove", body: {}, done: -> { Run.exists?(kind: "copy_send", status: "na-fila") }, real: true, approvals: 2 },
    # The closing of a folder, and its way back (P6-06f).
    "opportunity_drive.close" => { command: "opportunity_drive.close", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/close", body: {}, done: -> { Run.exists?(kind: "folder_send", status: "na-fila") }, real: true, approvals: 2 },
    "opportunity_drive.reopen" => { command: "opportunity_drive.reopen", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/reopen", body: {}, done: -> { Run.exists?(kind: "folder_send", status: "na-fila") }, real: true, approvals: 2 },
    # Its new name over one that somebody gave (P6-06i).
    "opportunity_drive.rename_over" => { command: "opportunity_drive.rename_over", gate: "exact_payload", alone: "gate_required", path: "/opportunity_drive/rename_over", body: {}, done: -> { Run.exists?(kind: "folder_send", status: "na-fila") }, real: true, approvals: 2 },
    # And his one yes to the folders a round of Auto-sync makes (P6-06b): it starts no run, and stays.
    "opportunity_drive.sync" => { command: "opportunity_drive.sync", gate: "exact_payload", alone: "forbidden_presence", path: "/opportunity_drive/sync", body: {}, done: -> { Approval.standing.exists? }, real: true, approvals: 2, in_person: true },
    # Documentos (P3-12c): the drop's move, confirmed on the very files it takes from their place. Each test's setup makes
    # its own file and puts its path here.
    "inbox.move" => { command: "inbox.move", gate: "confirm", alone: "gate_required", scope: :document, provenance: true,
      path: "/documentos/movimentos", body: { paths: [] },
      done: -> { Original.exists?(origin: "movido", status: "inbox") && GATES["inbox.move"][:body][:paths].none? { |path| File.exist?(path) } }, real: true },
    # The discard (P3-12b): the reason gate's dialog, the reason in the act's history. A fact, so an agent alone with a
    # reason acts, and an unattended run too; nothing of the owner's is taken by it, and the undo is #70's.
    "inbox.discard" => { command: "inbox.discard", gate: "reason", alone: :acts, unattended: :acts, provenance: true,
      path: "/documentos/SRC-0905/descarte", body: {}, real: true,
      done: -> { Original.find_by!(code: "SRC-0905").discarded? } },
    # The `processes` extension's Aposentar (P3-11a): an owner act behind the reason gate, served at the Core's door
    # (ExtensionCommandsController), its form the extension's page.
    "processes.retire" => { command: "processes.retire", gate: "reason", alone: "gate_required", path: "/processes/retire",
      body: { code: "PROC-0092" }, real: true, done: -> { Processes::Process.find_by_code!("PROC-0092").status == "aposentado" } },
    # The `opportunities` extension's Promover (P3-11b): an owner act behind the structural gate, at the same door,
    # whose dialog shows the diff the promotion makes and writes every level's PlanChange with the owner's approval.
    "opportunities.promote" => { command: "opportunities.promote", gate: "structural", alone: "gate_required", path: "/opportunities/promote",
      body: { code: "OPP-0091", level: "goal" }, real: true, done: -> { Opportunities::Opportunity.find_by_code!("OPP-0091").promoted? } }
  }.freeze

  # The catalog's gated commands, each with the gate it declares, read from the rows above: a gated command with no row
  # fails the test below, so every one has its request test here.
  CATALOG = GATES.values.select { it[:real] }.to_h { [ it[:command], it[:gate] || GATES.key(it) ] }.freeze

  # What the ticket of each gated command binds beside its params (ADR-0003, #102): a new one says which it is here, or the
  # tests below fail, and they hold each to what it says.
  #
  # `plan`: it writes, settles or rests on more than its params, so its `gate_plan` works that out: shown and bound as one.
  PLANNED = %w[
    actions.merge proposals.accept review.accept_batch people.merge questions.answer questions.resume questions.retract_answer
    plan.add_goal plan.revise_goal plan.close_goal plan.remove_goal plan.add_project plan.revise_project plan.close_project plan.remove_project
    decisions.supersede opportunities.promote memory.rebuild memory.update focus.apply focus.remove opportunity_drive.make opportunity_drive.remove opportunity_drive.page_make opportunity_drive.page_sync opportunity_drive.page_add_rows opportunity_drive.page_suggest opportunity_drive.page_remove opportunity_drive.copy_make opportunity_drive.copy_remove opportunity_drive.close opportunity_drive.reopen opportunity_drive.rename_over opportunity_drive.sync
  ].freeze
  # It binds something of its own, which its controller shows: the key it adds.
  OWN = { "inbox.move" => "files", "settings.door_on" => "declaration", "doors.export_send" => %w[ kind export title folder document expects create_if_gone content ] }.freeze
  # It writes what its params say, to the record its address names, and nothing else: why that is enough, the columns it
  # writes and the event's keys that hold what the dialog does not show, and every address it can act on here, where the test below runs it and compares.
  PARAMS_ONLY = {
    "settings.developer_mode_on" => [ "a switch: the words he types are the whole of it", %w[ preferences.developer_mode ], -> { Preference.current.save! && [ [ "/configuracoes/extensoes/modo-desenvolvedor" ] ] } ],
    "runs.cancel" => [ "it stops the run its address names, whose title never changes, and the step an interruption left half done waits again",
      %w[ runs.status runs.finished_at run_steps.state run_steps.started_at event.kind event.step ],
      -> { Run.all.reject { it.finished? }.map { [ "/execucoes/#{it.id}/cancelamento" ] } } ],
    "proposals.reject" => [ "it writes his reason; what a proposal asks never changes", %w[ proposals.closed_on proposals.reason proposals.status ],
      -> { Proposal.pending.map { [ "/revisao/#{it.code}/rejeicao" ] } } ],
    "questions.drop" => [ "it writes his reason; a question's text never changes", %w[ questions.drop_reason questions.status ],
      -> { Question.where(status: %w[ aberta respondida ]).map { [ "/revisao/#{it.code}/descarte" ] } } ],
    "inbox.discard" => [ "it writes his reason; an original's file, kind and text never change",
      %w[ originals.status originals.discard_reason originals.updated_at event.original_discarded ],
      -> { Original.inbox.order(:id).map { [ "/documentos/#{it.code}/descarte" ] } } ],
    "processes.retire" => [ "it writes the stage and his reason on the process its code names", %w[ processes_processes.retired_reason processes_processes.status ],
      -> { Processes::Process.where.not(status: "aposentado").map { [ "/processes/retire", { code: it.code } ] } } ]
  }.freeze

  # The states these acts lead to, which their names say.
  STATES = %w[ rejeitada descartada aposentado cancelado canceled ].freeze

  # A second record of Heitor-demo, for the merge's rows; and the portfolio extensions on, whose gated commands are
  # real rows.
  setup do
    acting_as(:owner) { Person.add(name: "Heitor-demo", slug: "heitor-demo-2") }
    acting_as(:owner) { extensions(:processes).turn_on; extensions(:opportunities).turn_on; extensions(:focus).turn_on; extensions(:opportunity_drive).turn_on }
    # Reconstruir's world (P5-10b): memory embed with the fake Hindsight, so the act passes the starter and the gate
    # is what refuses — an agent alone and an unattended run by presence, exactly as the Memória screen's own tests do.
    acting_as(:owner) { extensions(:hindsight).turn_on; MemorySetup.create!(mode: "embed") unless MemorySetup.current.persisted? }
    # And Atualizar's (P5-10h), as the sweeps build it: a server that answers, of another image than the pin, and the one written down.
    an_update_to_make
    acting_as(:owner) { export_to_drive.then { |export| GATES["doors.export_send"][:body][:digest] = export.drive.digest } }
    # Foco's world is slow to make (an agent connected, a send), so only its own rows have it.
    sends_to_the_calendar.each { |act, body| GATES["focus.#{act}"][:body].replace(body) } if name.include?("focus.")
    closings_on_drive.slice(:close, :reopen).each { |act, body| GATES["opportunity_drive.#{act}"][:body].replace(body) } if name.match?(/opportunity_drive\.(?:close|reopen)/)
    GATES["opportunity_drive.rename_over"][:body].replace(renames_on_drive[:rename_over]) if name.match?(/opportunity_drive\.rename/)
    folders_on_drive.each { |act, body| GATES["opportunity_drive.#{act}"][:body].replace(body) } if name.match?(/opportunity_drive\.(?!close|reopen|rename)/)
    GATES["inbox.move"][:body][:paths].replace([ drop_file(drop_folder.join("contrato.txt"), "Contrato da reforma da padaria").to_s ])
  end

  test "keeps a request test here for every gated command of the catalog" do
    gated = Brain::Commands::Catalog.entries.reject { it.gate == "none" }.to_h { [ it.name, it.gate ] }

    assert_equal gated, CATALOG, "a gated command without its row here: add it to GATES, with real: true"
  end

  test "makes every gated command say what its ticket binds, the extensions' that are off too" do
    gated = Brain::Commands::Catalog.entries.reject { it.gate == "none" }.map(&:name) |
      ExtensionCommand.all.reject { it.declaration.gate == "none" }.map(&:name)

    assert_equal gated.sort, [ *PLANNED, *OWN.keys, *PARAMS_ONLY.keys ].sort,
      "a gated command that does not say what it binds: PLANNED with a `gate_plan` when it writes more than its params, else PARAMS_ONLY with why"
    structural = Brain::Commands::Catalog.entries.select { it.gate == "structural" }.map(&:name)
    assert_empty structural - PLANNED, "a structural gate always shows its plan"
  end

  GATES.select { |_, call| call[:real] }.each do |row, call|
    test "binds what #{row} says it does, and no less" do
      gates = as_owner(row) { gates_built { open_gate(row, call) } }
      extra = gates.map { it.payload.stringify_keys.except("code").keys - Brain::Commands::Catalog.find(call[:command]).declaration.params.keys.map(&:to_s) }.uniq

      expected = PLANNED.include?(call[:command]) ? [ "plan" ] : Array(OWN[call[:command]])
      assert_equal [ expected ], extra
      if expected == [ "plan" ]
        gates.each { |gate| assert gate.payload.stringify_keys["plan"].to_h.any? }
        assert_select "[data-gate-preview], [data-gate-payload]", text: /\S/
      end
    end
  end

  PARAMS_ONLY.each do |command, (why, columns, addresses)|
    test "writes with #{command}, on every record it can act on, no more than its dialog and its answer here say" do
      assert_predicate why, :present?
      row, given = GATES.find { |_, call| call[:command] == command }.first, "um motivo digitado agora"
      acts = instance_exec(&addresses)
      assert_predicate acts, :any?

      acts.each do |path, body|
        ApplicationRecord.transaction(requires_new: true) do
          as_owner(row) do
            post path, params: body || {}, headers: PAGE
            shown = css_select("dialog#gate-dialog").text
            rows, last = every_row, Event.maximum(:id).to_i
            post path, params: { **body.to_h, **(reasoned(row).any? ? { reason: given } : {}), gate: { ticket: ticket_in, typed: "ok" } }, headers: PAGE
            assert_response :redirect, path

            assert_empty written_since(rows).keys - columns, "#{path} writes what its answer in PARAMS_ONLY does not say"
            unsaid = Event.where(id: last.succ..).where.not(action: "approval_granted").flat_map { texts_in(it.particulars.except("before", "voice", *columns.filter_map { |name| name[/\Aevent\.(.+)/, 1] })) }
              .reject { |text| shown.include?(text) || text == given || text.in?(STATES) }
            assert_empty unsaid, "#{path} records what its dialog does not show"
          end
          raise ActiveRecord::Rollback
        end
      end
    end
  end

  # What an agent or an import may have written, in every record a gate names: a false line, a false end of the quotation,
  # and every character that would hide it. FALSO is only ever read inside a quotation.
  FALSE_WORDS = "Luz\n\u2028\u2029\u0085FALSO: nada muda.\u202e” FALSO \"#{" " * 90}FALSO\u3164\u2800\u115f\u200b<b>FALSO</b>"
  TEXTS = { "Task" => %i[ title ], "Goal" => %i[ title why ], "Project" => %i[ title ], "Person" => %i[ name role email ], "PersonAlias" => %i[ name ], "Question" => %i[ text answer ],
    "Proposal" => %i[ summary ], "Decision" => %i[ title ], "Opportunities::Opportunity" => %i[ problem ], "Processes::Process" => %i[ title ] }.freeze

  GATES.each do |row, call|
    test "tells Brain's words from what somebody wrote in every line of #{row}" do
      TEXTS.each do |model, columns|
        columns.each { |column| model.constantize.where.not(column => nil).each { |record| record.update_columns(column => "#{FALSE_WORDS}#{record.id}") } }
      end
      # The plan refuses a line break in a title, so an opportunity's, which becomes one, has none.
      Opportunities::Opportunity.find_each { it.update_columns(title: "#{FALSE_WORDS.delete("\n\u2028\u2029\u0085")}#{it.id}") }

      as_owner(row) do
        open_gate(row, call)
        gate_lines_shown.each do |line|
          assert_no_match(/FALSO/, words_of_brain(line))
          assert_no_match(/[\n\r]|#{Brain::Invisible::HIDDEN}/, line)
        end
        assert_no_match(/<b>FALSO/, response.body)
      end
    end
  end

  test "names each row's command, and the gate it declares" do
    GATES.each do |row, call|
      declared = Brain::Commands::Catalog.find(call[:command])&.declaration || GateFixturesController.command_declarations.values.find { it.name == call[:command] }

      assert declared, "#{row}: no command #{call[:command]}"
      assert_equal gate_of(row), declared.gate, row
    end
  end

  GATES.each do |gate, call|
    test "refuses the owner's #{gate} call that has no answer to its gate, and writes nothing" do
      as_owner(gate) do
        assert_no_difference -> { Approval.count } do
          process verb_of(gate), "#{call[:path]}.json", params: call[:body].merge(reasoned(gate)).to_json, headers: { "Content-Type" => "application/json" }
        end

        assert_response :forbidden
        assert_equal "gate_required", response.parsed_body.dig("error", "code")
        assert_not call[:done].()
      end
    end

    test "opens the #{gate} gate's dialog over the owner's page, then acts once with his answer and records his approval via ui" do
      as_owner(gate) do
        assert_no_difference -> { Approval.count } do
          process verb_of(gate), call[:path], params: scoped(gate, call[:body]), headers: PAGE
        end

        assert_response :unprocessable_content
        assert_equal "text/vnd.turbo-stream.html", response.media_type
        assert_match %r{<turbo-stream action="update" target="gate">}, response.body
        assert_match %r{<dialog id="gate-dialog"[^>]+data-gate="#{gate_of(gate)}"}, response.body
        assert_no_match %r{data-gate-error}, response.body, "the first dialog shows no refusal"
        key = gate_of(gate) == "confirm" ? "a" : "Meta+Enter Control+Enter"
        assert_match %r{<button type="submit"[^>]+data-command="gate-submit"[^>]+aria-keyshortcuts="#{Regexp.escape(key)}"}, response.body, "Aceitar is a, as pick D shows"
        assert_not call[:done].()

        assert_difference -> { Approval.count }, call.fetch(:approvals, 1) do
          process verb_of(gate), call[:path], params: scoped(gate, call[:body]).merge(answer(gate)), headers: PAGE
        end

        assert_response :redirect
        assert call[:done].()

        approval = Approval.last
        assert_equal [ "owner", "ui", nil ], [ approval.presence, approval.via, approval.quote ]
        assert approval.nonce.present?
        assert_equal Event.where(id: approval.approvable_id).sole, approval.approvable
        assert_equal approval.command, approval.events.sole.particulars["command"]
      end
    end

    test "lets an agent relaying the owner's literal yes through the #{gate} gate, recorded via cli with his words" do
      relay_call call, gate, quote: YES
      # A yes that stays is given by him alone: his words, relayed, are not enough.
      next assert_refused("forbidden_presence", call) if call[:in_person]

      assert_predicate @answer, :successful?, @answer.body
      assert call[:done].()
      approval = Approval.last
      assert_equal [ "agent", "cli", YES, nil ], [ approval.presence, approval.via, approval.quote, approval.nonce ]
    end

    test "refuses an agent relaying words that are not the owner's yes through the #{gate} gate" do
      relay_call call, gate, quote: NOT_A_YES

      assert_refused call[:in_person] ? "forbidden_presence" : "gate_required", call
    end

    # An agent alone takes no approval: the owner's ticket it carries is dropped, and its command's class refuses it (the
    # layer's policy, or the model's own owner check, each with its own code), so nothing happens and nothing is approved.
    test "refuses an agent alone at the #{gate} gate, and an owner's ticket it carries does not help" do
      ticket = as_owner(gate) { open_gate(gate, call) }
      reset!

      assert_no_difference -> { Approval.count } do
        token_call call, gate, scopes: %w[ read write ], extra: { gate: { ticket:, typed: "ok" }, prov: "observado", source: "SRC-0001" }.slice(*agent_keys(gate))
      end

      case call[:alone]
      when :acts
        assert_equal 200, @answer.status, @answer.body
        assert call[:done].(), "an agent alone does what its fact's class lets it, and approves nothing"
      when :proposes
        assert_equal 200, @answer.status, @answer.body
        assert @answer.parsed_body.dig("data", "proposal").present?, "with no decider, it proposes to the owner"
        assert_not call[:done].()
      else
        assert_equal Brain::Error.for(call[:alone]).status, @answer.status, @answer.body
        assert_equal call[:alone], @answer.parsed_body.dig("error", "code")
        assert_not call[:done].()
      end
    end

    test "refuses an unattended run at the #{gate} gate (D-10)" do
      token_call call, gate, scopes: %w[ read write ], presence: "unattended", extra: { prov: "observado", source: "SRC-0001" }.slice(*agent_keys(gate))

      if call[:unattended] == :acts
        assert_equal 200, @answer.status, @answer.body
        assert call[:done].()
      else
        assert_refused "forbidden_presence", call
      end
    end
  end

  %w[ structural reason ].each do |gate|
    test "asks the #{gate} gate's reason again, with no prefill, while it is missing or blank, unicode spaces included" do
      call = GATES.fetch(gate)

      as_owner do
        post call[:path], params: scoped(gate, call[:body].merge(reason: "veio no primeiro envio")), headers: PAGE
        assert_match %r{<textarea[^>]+name="item\[reason\]"[^>]*>\s*</textarea>}, response.body, "the reason field is empty"

        [ nil, "", "   ", " ", " ", "\u0085", " \t\n " ].each do |blank|
          post call[:path], params: scoped(gate, call[:body].merge(reason: blank)).merge(gate: { ticket: ticket_in }), headers: PAGE

          assert_response :unprocessable_content, blank.inspect
          assert_match %r{data-gate-error="reason"}, response.body, blank.inspect
          assert_not call[:done].(), blank.inspect
        end
      end
    end

    test "refuses an agent relaying the owner at the #{gate} gate without a reason" do
      call = GATES.fetch(gate)
      token_call call, gate, scopes: %w[ read write relay ], extra: { quote: YES }, reason: false

      assert_refused "gate_required", call
      assert_equal "reason", @answer.parsed_body.dig("error", "field")
    end
  end

  test "keeps the owner's reason in the act's history" do
    as_owner do
      open_gate("reason", GATES["reason"])
      post GATES["reason"][:path], params: scoped("reason", {}).merge(answer("reason")), headers: PAGE
    end

    assert_equal REASON, Task.find_by_code!("TASK-0901").events.where(action: "task_dropped").sole.particulars["reason"]
  end

  test "compares the typed consent with ok once the ASCII spaces at either end are gone: anything else is refused, nothing changes" do
    as_owner("typed_consent") do
      [ "", "OK", "Ok", " OK ", "o k", "ok.", "okk", "ок", "ok\u00a0", "\u00a0ok", "\u200bok", "\tok", "ok\n", "\u0085ok", "ok\u2028",
        "sim", "aprovo" ].each do |typed|
        post GATES["typed_consent"][:path], headers: PAGE
        post GATES["typed_consent"][:path], params: { gate: { ticket: ticket_in, typed: } }, headers: PAGE

        assert_response :unprocessable_content, typed.inspect
        assert_match %r{data-gate-error="typed"}, response.body, typed.inspect
        assert_not Preference.current.developer_mode, typed.inspect
      end
    end
  end

  test "takes the owner's typed ok with ASCII spaces at either end, as his pick D trims them" do
    [ " ok", "ok ", "  ok  " ].each do |typed|
      as_owner("typed_consent") do
        post GATES["typed_consent"][:path], headers: PAGE
        post GATES["typed_consent"][:path], params: { gate: { ticket: ticket_in, typed: } }, headers: PAGE

        assert_response :see_other, typed.inspect
        assert Preference.current.developer_mode, typed.inspect
      end
      acting_as(:owner) { Preference.current.turn_off_developer_mode }
    end
  end

  # Developer mode reads the gate's answer as Gateable does (gate_answer), so the owner's ticket and typed ok an agent
  # alone carries never reach the model: it is refused for want of the owner's typed word, not for its own voice.
  test "drops the typed ok an agent alone carries before developer mode reads it" do
    token_call GATES["typed_consent"], "typed_consent", scopes: %w[ read write ], extra: { gate: { typed: "ok" } }

    assert_refused "gate_required", GATES["typed_consent"]
    assert_equal I18n.t("preferences.refusals.developer_mode_typed", action: "preference_developer_mode_enabled"), @answer.parsed_body.dig("error", "message")
  end

  test "takes only the owner's literal ok as a relayed typed consent" do
    call = GATES.fetch("typed_consent")

    [ "aprovo", "pode ligar", "okay" ].each do |quote|
      relay_call call, "typed_consent", quote: quote
      assert_refused "gate_required", call
    end

    relay_call call, "typed_consent", quote: " OK "
    assert_equal 200, @answer.status, @answer.body
  end

  test "approves once: a replayed ticket opens the gate again and writes nothing" do
    as_owner do
      ticket = open_gate("exact_payload", GATES["exact_payload"])
      post GATES["exact_payload"][:path], params: scoped("exact_payload", GATES["exact_payload"][:body]).merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other

      assert_no_difference [ -> { Approval.count }, -> { Event.count } ] do
        post GATES["exact_payload"][:path], params: scoped("exact_payload", GATES["exact_payload"][:body]).merge(gate: { ticket: }), headers: PAGE
      end

      assert_response :unprocessable_content
      assert_match %r{data-gate-error[^>]*>.*já foi usada}m, response.body
      assert_not_equal ticket, ticket_in, "the dialog carries a fresh ticket"
    end
  end

  test "approves once when two submits race: the second one's act rolls back at the unique nonce, with a refusal, not an error" do
    as_owner do
      post "/fixtures/gates/race/TASK-0901", headers: PAGE

      assert_no_difference [ -> { Event.where(action: "task_parked").count }, -> { Approval.where(command: "fixtures.gate_race").count } ] do
        post "/fixtures/gates/race/TASK-0901", params: { gate: { ticket: ticket_in } }, headers: PAGE
      end

      assert_response :unprocessable_content
      assert_match %r{já foi usada}, response.body
      assert_not Task.find_by_code!("TASK-0901").parked?
    end
  end

  test "cancels the approval when the payload changes after the dialog opened, and shows the new one" do
    call = GATES["exact_payload"]

    as_owner do
      ticket = open_gate("exact_payload", call)
      first_digest = response.body[/data-gate-digest>(\h+)</, 1]

      post call[:path], params: scoped("exact_payload", title: "Outro título que ninguém viu").merge(gate: { ticket: }), headers: PAGE

      assert_response :unprocessable_content
      assert_match %r{o conteúdo mudou}, response.body
      assert_match %r{Outro título que ninguém viu}, response.body, "the dialog shows the new payload"
      assert_not_equal first_digest, response.body[/data-gate-digest>(\h+)</, 1]
      assert_equal "Conferir o forno a lenha", Task.find_by_code!("TASK-0901").title
    end
  end

  test "binds the destination too: the same payload bound elsewhere is refused" do
    call = GATES["exact_payload"]

    as_owner do
      ticket = open_gate("exact_payload", call)
      GateFixturesController.destination = "Google Drive, pelo agente"

      post call[:path], params: scoped("exact_payload", call[:body]).merge(gate: { ticket: }), headers: PAGE

      assert_response :unprocessable_content
      assert_match %r{o conteúdo mudou}, response.body
      assert_not call[:done].()
    end
  ensure
    GateFixturesController.destination = "Google Agenda, pelo agente"
  end

  # A list the owner emptied comes to the dialog as `[]` and must go back as `[]`: a blank `name[]` the command layer reads
  # back as an empty list (Commandable#as_typed), so the ticket's digest still matches and the act runs with the key there.
  test "carries an empty list through the dialog and back, so the ticket still matches and the act gets the empty list" do
    call = GATES["exact_payload"]

    as_owner do
      post call[:path], params: { "item[title]" => call[:body][:title], "item[tags][]" => "" }, headers: PAGE

      assert_response :unprocessable_content
      assert_match %r{<input type="hidden" name="item\[tags\]\[\]" value=""}, response.body
      assert_match %r{&quot;tags&quot;: \[\]}, response.body, "the payload shows the empty list"

      post call[:path], params: dialog_fields, headers: PAGE

      assert_response :see_other, response.body
      assert call[:done].()
      bound = { command: "fixtures.gate_door", destination: "Google Agenda, pelo agente", payload: { "title" => call[:body][:title], "tags" => [] } }
      assert_equal Approval.digest(bound), Approval.last.payload_digest, "the act ran with the key there, as []"
    end
  end

  test "shows the exact payload with its destination and short digest, and binds the whole digest of both" do
    call = GATES["exact_payload"]

    as_owner do
      post call[:path], params: scoped("exact_payload", call[:body].merge(tags: %w[ forno lenha ], count: 2)), headers: PAGE

      bound = { command: "fixtures.gate_door", destination: "Google Agenda, pelo agente",
        payload: { "title" => call[:body][:title], "tags" => %w[ forno lenha ], "count" => 2 } }
      assert_match %r{destino: Google Agenda, pelo agente}, response.body
      assert_match %r{data-gate-digest>#{Approval.digest(bound).first(8)}<}, response.body
      assert_match %r{name="item\[tags\]\[\]" value="lenha"}, response.body

      post call[:path], params: scoped("exact_payload", call[:body].merge(tags: %w[ forno lenha ], count: 2)).merge(gate: { ticket: ticket_in }), headers: PAGE
      assert_equal Approval.digest(bound), Approval.last.payload_digest
    end
  end

  test "refuses a ticket that expired, was forged, belongs to another command, or is no ticket at all" do
    as_owner do
      door = GATES["exact_payload"]
      expired = open_gate("exact_payload", door)
      other = open_gate("confirm", GATES["confirm"])
      forged = Gate.new(Brain::Commands::Declaration.build("fixtures.gate_door", controller_path: "x", action: :x, kind: :door, gate: :exact_payload,
        irreversible: true, ui: false, example: {}), payload: {}, destination: "x").ticket

      travel Gate::TICKET_TTL + 1.minute do
        post door[:path], params: scoped("exact_payload", door[:body]).merge(gate: { ticket: expired }), headers: PAGE
        assert_match %r{expirou}, response.body
      end

      [ other, forged, "nada", "x" * 5_000, expired.sub(/.\z/) { it == "a" ? "b" : "a" } ].each do |ticket|
        post door[:path], params: scoped("exact_payload", door[:body]).merge(gate: { ticket: }), headers: PAGE

        assert_response :unprocessable_content, ticket.first(40)
        assert_not door[:done].(), ticket.first(40)
      end
      assert_equal 0, Approval.count
    end
  end

  # -- what the gate reads, and when (#102) ----------------------------------------------------------------------------------

  # Opening a dialog writes nothing, so it must not queue behind a long writer for SQLite's one write lock; the answer
  # reads all the act rests on, the record a `before_action` loads included, in the transaction that holds the act.
  { "actions.merge" => Task, "plan.revise_goal" => Goal }.each do |row, model|
    test "opens the #{row} dialog in no transaction, and reads what the act rests on in the act's own" do
      as_owner(row) do
        outside = ApplicationRecord.connection.open_transactions
        assert_equal [ outside ], transactions_finding(model) { open_gate(row, GATES[row]) }.uniq

        answer = answer(row)
        read = transactions_finding(model) { process verb_of(row), GATES[row][:path], params: scoped(row, GATES[row][:body]).merge(answer), headers: PAGE }
        assert_response :see_other
        assert_operator read.min, :>, outside, read.inspect
      end
    end
  end

  test "reads from the database what the request had read before the act's transaction, never from its query cache" do
    call = GATES["actions.merge"]

    as_owner("actions.merge") do
      ticket = open_gate("actions.merge", call)
      # Another connection's write, which this one's cache cannot know of, just after this request read the same row.
      before_the_gate(Tasks::MergesController) do
        Task.find_by_code!("TASK-0904")
        ApplicationRecord.connection.raw_connection.execute("UPDATE tasks SET title = 'Título do agente' WHERE code = 'TASK-0904'")
      end

      post call[:path], params: call[:body].merge(gate: { ticket: }), headers: PAGE
      assert_response :unprocessable_content
      assert_match %r{o conteúdo mudou}, response.body
      assert_match %r{Título do agente}, response.body
      assert_not call[:done].()
    end
  ensure
    Tasks::MergesController.remove_method(:read_extension_views)
  end

  test "takes back a refused act even when the controller's own callback answers the refusal" do
    confirm = GateFixturesController.instance_method(:confirm)
    GateFixturesController.around_action(:swallow)
    GateFixturesController.define_method(:swallow) do |&block|
      block.call
    rescue Brain::Error::Validation
      head :no_content
    end
    GateFixturesController.define_method(:confirm) { Task.find_by_code!(params[:id]).park; raise Brain::Error::Validation, "depois de gravar" }

    as_owner do
      ticket = open_gate("confirm", GATES["confirm"])
      assert_no_difference(-> { Event.count }) { post GATES["confirm"][:path], params: { gate: { ticket: } }, headers: PAGE }
      assert_response :no_content
      assert_not GATES["confirm"][:done].()
    end
  ensure
    GateFixturesController.skip_around_action(:swallow)
    GateFixturesController.remove_method(:swallow)
    GateFixturesController.define_method(:confirm, confirm)
  end

  # A refusal of that kind from before the gate was worked out has no dialog to come back with: it is said as it is.
  test "says a gate_required raised before there was a gate as the refusal it is" do
    dialogs = 0
    GateFixturesController.define_method(:gate_payload) { raise Brain::Error::GateRequired, "antes do portão" }
    GateFixturesController.define_method(:show_gate) { |*args, **options| dialogs += 1; super(*args, **options) }

    as_owner do
      post GATES["confirm"][:path], headers: PAGE
      assert_response :unprocessable_content
      assert_equal [ "append", "toasts" ], css_select("turbo-stream").first.then { [ it["action"], it["target"] ] }
      assert_match "antes do portão", CGI.unescapeHTML(response.body)
      assert_equal 0, dialogs, "Rails would hide the dialog's own failure behind the refusal that caused it"
      post "#{GATES["confirm"][:path]}.json", params: {}.to_json, headers: { "Content-Type" => "application/json" }
      assert_equal [ 403, "antes do portão" ], [ response.status, response.parsed_body.dig("error", "message") ]
    end
  ensure
    GateFixturesController.remove_method(:gate_payload, :show_gate)
  end

  test "renders the dialog on a page of its own for a submit that is not Turbo's, with Cancelar back where the owner was" do
    get "/dev/session"
    post "/configuracoes/extensoes/modo-desenvolvedor", headers: { "Referer" => "http://127.0.0.1/configuracoes/extensoes" }

    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=typed_consent]" do
      assert_select "a[data-dialog-target=dismiss][href=?]", "http://127.0.0.1/configuracoes/extensoes"
      assert_select "button[type=submit][aria-keyshortcuts='Meta+Enter Control+Enter'], button[type=submit][data-command=gate-submit]"
      assert_select "[data-gate-preview]", text: /pode mandar dados para fora desta máquina sem passar pelo Brain, que não vê nem impede/
      assert_select "[data-gate-preview]", { text: /Nada sai/, count: 0 }, "a native's code opens its own connections"
    end
    assert_no_broken_text
  end

  private
    # Every row of the database but what each act leaves of itself: its events, its approval, and the counters.
    def every_row
      kept_out = %w[ events approvals id_sequences schema_migrations ar_internal_metadata ]
      (ApplicationRecord.connection.tables - kept_out).to_h do |table|
        [ table, ApplicationRecord.connection.select_all("SELECT rowid AS row_key, * FROM #{ApplicationRecord.connection.quote_table_name(table)}").index_by { it["row_key"] } ]
      end
    end

    # The columns that hold something else now, as `table.column`, but the time a row changed: a new row is all of its.
    def written_since(before)
      every_row.each_with_object({}) do |(table, rows), written|
        rows.each do |key, row|
          row.each { |column, value| written["#{table}.#{column}"] = value if value != before[table].dig(key, column) && column.exclude?("updated_at") }
        end
        written["#{table} (gone)"] = true if (before[table].keys - rows.keys).any?
      end
    end

    def texts_in(value)
      case value
      when Hash then value.values.flat_map { texts_in(it) }
      when Array then value.flat_map { texts_in(it) }
      when String then [ value ]
      else []
      end
    end

    # The gates the request built, in order.
    def gates_built
      built, make = [], Gate.method(:new)
      Gate.define_singleton_method(:new) { |*args, **options| make.call(*args, **options).tap { built << it } }
      yield
      built
    ensure
      Gate.singleton_class.remove_method(:new)
    end

    # How many transactions were open each time the request looked a record up by its code.
    def transactions_finding(model)
      depths, find = [], model.method(:find_by_code!)
      model.define_singleton_method(:find_by_code!) { |code| depths << ApplicationRecord.connection.open_transactions; find.call(code) }
      yield
      depths
    ensure
      model.singleton_class.remove_method(:find_by_code!)
    end

    # Runs the block in the request's last callback before its gate.
    def before_the_gate(controller, &block)
      controller.define_method(:read_extension_views) { super().tap { block.call } }
    end

    # As the owner, on the test's routes, or the app's own for a real command.
    def as_owner(gate = nil, &block)
      on_routes_of(gate) do
        get "/dev/session"
        block.call
      end
    end

    # What an agent alone sends: the owner's ticket, and a provenance where its command takes one (C-05).
    def agent_keys(row)
      row.in?(%w[ reason runs.cancel ]) || GATES.dig(row, :provenance) ? %i[ gate prov source ] : %i[ gate ]
    end

    # The row's verb: POST, unless it says another (Desfazer a resposta is a DELETE).
    def verb_of(row)
      GATES.dig(row, :method) || :post
    end

    # The gate a row's command declares.
    def gate_of(row)
      GATES.dig(row, :gate) || row
    end

    def on_routes_of(row, &block)
      GATES.dig(row, :real) ? block.call : draw_gate_fixtures(&block)
    end

    def reasoned(row)
      Gate::REASONED.include?(gate_of(row)) ? { reason: REASON } : {}
    end

    # The params as the owner's form sends them: nested under the command's scope key, when it has one (the test's own
    # commands but confirm's are scoped `item`; a real one's row names its own, or sends none).
    def scoped(row, params)
      scope_of(row) ? { scope_of(row) => params } : params
    end

    # The key a row's form nests its params under: its own (a real command's), `item` for the test's own but confirm's.
    def scope_of(row)
      GATES.dig(row, :scope) || (:item unless GATES.dig(row, :real) || row == "confirm")
    end

    def answer(row)
      params = { gate: { **tickets_in, typed: ("ok" if gate_of(row) == "typed_consent") }.compact }
      return params unless Gate::REASONED.include?(gate_of(row))

      reasoned = GATES.fetch(row)[:body].merge(reason: REASON)
      scope_of(row) ? params.merge(scope_of(row) => reasoned) : params.merge(reasoned)
    end

    # Opens the gate's dialog as the owner's page does, and answers its ticket (a batch's first).
    def open_gate(gate, call)
      process verb_of(gate), call[:path], params: scoped(gate, call[:body]), headers: PAGE
      response.body[/name="gate\[tickets?\](?:\[[^\]]+\])?" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end

    # What the dialog's form posts back: every hidden field it carries, in its order, as a browser would send them.
    def dialog_fields
      form = response.body[%r{<dialog id="gate-dialog".*?</dialog>}m]
      form.scan(%r{<input type="hidden" name="([^"]+)" value="([^"]*)"}).map { |name, value| [ name, CGI.unescapeHTML(value) ] }
        .then { URI.encode_www_form(it) }
    end

    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end

    # What the dialog carries: its ticket, or a batch's tickets, one per item (P3-08).
    def tickets_in
      tickets = response.body.scan(/name="gate\[tickets\]\[([^\]]+)\]" value="([^"]+)"/).to_h
      tickets.any? ? { tickets: } : { ticket: ticket_in }
    end

    def relay_call(call, gate, quote:)
      token_call call, gate, scopes: %w[ read write relay ], extra: { quote: }
    end

    def token_call(call, gate, scopes:, presence: "agent", extra: {}, reason: true)
      body = call[:body].merge(extra)
      body = body.merge(reasoned(gate)) if reason

      on_routes_of(gate) do
        Brain::BearerAuth.with_tokens("t" => { scopes:, presence: }) do
          process verb_of(gate), "#{call[:path]}.json", params: body.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
          @answer = response
        end
      end
    end

    # What a token's call was answered (the test's routes are gone once it returns, and the session with them).
    def assert_refused(code, call)
      assert_equal Brain::Error.for(code).status, @answer.status, @answer.body
      assert_equal code, @answer.parsed_body.dig("error", "code")
      assert_not call[:done].()
    end
end
