# A command's address with its params filled (spec/03 §1): the catalog's path, and for a route that names a record, the
# record, given or made once per test as the owner. The catalog's parity test and the activity's every-family test run
# each command's own example at these addresses.
module CatalogSamples
  include DropFixtures
  include GitFixtures
  include FullMemory
  include QuickNotes
  # The memory entries that start a job are drained through it, and `memory.update`'s example takes its world from it.
  include SweepMemoryRuns

  # A path's params, for the commands whose route names a record: the params, or a call that makes the record, run as
  # the owner. The runs are those of test/fixtures/runs.yml, one per command, as each example changes its run.
  SAMPLES = {
    "actions.update" => { id: "TASK-0902" },
    "plan.add_deliverable" => { project_id: "PROJ-91" },
    "plan.revise_deliverable" => { id: "PROJ-91.2" }, "plan.set_deliverable" => { deliverable_id: "PROJ-92.1" },
    "plan.revise_goal" => { id: "GOAL-92" }, "plan.close_goal" => { goal_id: "GOAL-91" }, "plan.add_project" => { goal_id: "GOAL-92" },
    "plan.revise_project" => { id: "PROJ-92" }, "plan.close_project" => { project_id: "PROJ-93" },
    "plan.declare_progress" => { node_id: "GOAL-92" }, "plan.retract_progress" => { node_id: "GOAL-91" },
    # A removal takes a node that nothing refers to: the frozen goal (which takes its project with it), and a project made
    # for the test, as the owner.
    "plan.remove_goal" => { id: "GOAL-93" },
    "plan.remove_project" => -> { { id: goals(:produtores).add_project(title: "Feira de produtores em janeiro").code } },
    "people.update" => { id: "sonia-demo" },
    "people.alias" => { person_id: "caio-demo" },
    # A second record of Heitor-demo, which the example merges into the first.
    "people.merge" => -> { { person_id: Person.add(name: "Heitor-demo", slug: "heitor-demo-2").slug } },
    "decisions.supersede" => { decision_id: "DEC-0903" },
    "deliveries.revise" => { id: "WIN-0901" },
    "events.undo" => -> { tasks(:forno).park.then { { event_id: tasks(:forno).events.sole.id } } },
    "runs.show" => { id: 9102 }, "runs.retry" => { run_id: 9101 }, "runs.resume" => { run_id: 9103 }, "runs.cancel" => { run_id: 9104 },
    # Revisão's writes (P3-08), each on a record no other example takes: the examples run one after another.
    "actions.merge" => { task_id: "TASK-0908" }, "actions.not_dup" => { task_id: "TASK-0908" },
    "proposals.accept" => { proposal_id: "PROP-0901" },
    "proposals.reject" => -> { { proposal_id: Proposal.propose(kind: "outro", summary: "Trocar a lenha de fornecedor", source: "SRC-0001", prov: "observado").code } },
    "questions.answer" => { question_id: "ASK-0901" }, "questions.drop" => { question_id: "ASK-0902" },
    "questions.reply" => { question_id: "ASK-0901" }, "questions.retract_answer" => { question_id: "ASK-0901" },
    # The questions loop (P4-10): the agent's record on an answered question of its own, and the resume on the permission
    # question whose run holds a session.
    "questions.applied" => { question_id: "ASK-0905" }, "questions.resume" => { question_id: "ASK-0904" },
    # A task's writes (P3-07), each on a task of its own, as the examples run one after another on the same fixtures.
    "actions.close" => -> { { task_id: Task.open(title: "Pagar a conta de luz da padaria").code } }, "actions.reopen" => { task_id: "TASK-0906" },
    "actions.drop" => { task_id: "TASK-0904" }, "actions.unpark" => { task_id: "TASK-0905" },
    "actions.park" => -> { { task_id: Task.open(title: "Afiar as facas de pão").code } }, # Revisão's merge takes TASK-0908
    "actions.confirm_due" => { task_id: "TASK-0903" }, "actions.move" => -> { { task_id: Task.open(title: "Lavar as assadeiras grandes").code } },
    "memory.conversation_rename" => { id: 9101 }, "memory.conversation_delete" => { id: 9102 },
    "memory.model_show" => { id: "mm-proj-91" },
    # The pipeline's (P4-06): the artifact on the inbox's Slack snapshot, the discard on the inbox's manual, and the archive
    # on an original of its own whose artifact is written, as the examples run one after another.
    "inbox.extract_text" => { document_id: "SRC-0905" }, "inbox.artifact_write" => { document_id: "SRC-0904" },
    "inbox.discard" => { document_id: "SRC-0905" }, "inbox.archive" => -> { { document_id: summarized_original.code } },
    # The note he edits (P3-16c), one of its own, with no agent on the inbox: inbox.agent_run's example leaves one.
    "inbox.note_update" => -> { InboxDump.active&.cancel; { document_id: quick_note.code } },
    # The notes and the marks (P3-12b): the note is the unseen one the seen_all example then marks with the rest.
    "inbox.seen" => { document_id: "SRC-0905" },
    # An export he asked to send to Drive (P6-03d), read, sent and left out: one of its own for each.
    "doors.export_show" => -> { { id: export_to_drive.code } }, "doors.export_send" => -> { { export_id: export_to_drive.code } },
    "doors.export_drop" => -> { { export_id: export_to_drive.code } },
    # The extensions' switches (P3-16b): one that turns on by itself, one that turns off by itself, and a native with no code in
    # this process.
    "settings.extension_on" => -> { Extension.find_or_create_by!(name: "granola") { it.version = "1.0.0" }.update_columns(enabled: false); { extension_name: "granola" } },
    "settings.extension_off" => -> { Extension.find_or_create_by!(name: "jira") { it.version = "1.0.0" }.update_columns(enabled: true); { extension_name: "jira" } },
    "settings.native_off" => -> { { name: native_sample } },
    # Saúde's fix (P3-16e), of a data folder that others may read, which is a safe one.
    "health.fix" => -> { @health_machine.mode = 0o755; { finding_check: "instance" } },
    # Configurações' writes (P3-13).
    "settings.area_update" => { slug: "producao" },
    "settings.shift_remove" => -> { { id: Shift.add(days: "7", start_time: "09:00", end_time: "12:00").sole.id } },
    "settings.source_update" => -> { { id: slack_source("slack-amostra-edicao").id } },
    "settings.source_remove" => -> { { id: slack_source("slack-amostra-tirar").id } },
    "settings.repository_remove" => -> { { id: Repository.create!(path: Dir.mktmpdir("repo-amostra")).id } },
    "settings.rule_withdraw" => -> { Harness.of("claude-code").rules_file.add("Bash(git:*)"); { agent: "claude-code" } },
    "settings.door_on" => { door: "backup" }, "settings.door_off" => -> { Extension.turn_on("focus"); DoorSetting.of([ "focus" ]).sole.turn_on; { door: "focus" } },
    "settings.number_key_set" => { page: "decisoes" }, "settings.number_key_reset" => -> { Preference.current.set_number_key("pessoas", "9"); { page: "pessoas" } },
    # A time the owner set for the Auto-sync (P4-11a), unless the add's example already did; the time is in the body.
    "settings.auto_sync_time_remove" => -> {
      acting_as(:owner) { Preference.current.add_auto_sync_time("07:40") } unless AutoSync::Settings.current.times.include?("07:40")
      {}
    },
    # The LLM slot of a hosted vendor takes a key; the demo's memory runs locally, so its example sets one first.
    "settings.credential_set" => -> { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "openai", "key" => "chave-demo-antes" } }); { slot: "llm" } }
  }.freeze

  # What a command acts on that its path does not name, made once per test as the owner: the profile, and the change an
  # agent proposed to it (C-10), which the demo's fixtures leave out (a fresh install has no profile).
  SETUPS = {
    # A look at the feed of releases, which has none (P3-16e), and a data folder that others may read.
    "settings.update_check" => -> { no_release }, "health.fix_safe" => -> { @health_machine.mode = 0o755 },
    # A retired process for the reinstate's example, as the examples run one after another (P3-11a).
    "processes.reinstate" => -> { processes_processes(:caixa).tap { it.retire(reason: "virou máquina") unless it.status == "aposentado" } },
    # A document is linked to a process while its extension is on (P3-11c). The unlink's setup makes the link it lifts, and
    # linking the same ref again is the same link, so the order of the examples never matters.
    "docs.link" => -> { Extension.turn_on("processes") },
    "docs.unlink" => -> { Extension.turn_on("processes"); DocLink.link(target: "PROC-0091", kind: "playbook", ref: "https://docs.google.com/document/d/1AbCdEfGhI/edit") },
    # The plan the examples name, by its first block or whole (P6-02b): the bakery's Monday shift and its two tasks with an effort.
    "focus.move" => -> { Focus::Plan.make }, "focus.take_out" => -> { Focus::Plan.make },
    "focus.show" => -> { Focus::Plan.proposed || Focus::Plan.make }, "focus.file" => -> { Focus::Plan.proposed || Focus::Plan.make },
    # What there is to send, and to take out (P6-02e).
    "focus.apply" => -> { sends_to_the_calendar }, "focus.remove" => -> { sends_to_the_calendar },
    # A folder to make, and one Brain made to take out (P6-06a).
    "opportunity_drive.make" => -> { folders_on_drive }, "opportunity_drive.remove" => -> { folders_on_drive },
    "opportunity_drive.page_make" => -> { folders_on_drive }, "opportunity_drive.page_sync" => -> { folders_on_drive }, "opportunity_drive.page_add_rows" => -> { folders_on_drive }, "opportunity_drive.page_suggest" => -> { folders_on_drive }, "opportunity_drive.page_remove" => -> { folders_on_drive },
    "opportunity_drive.copy_make" => -> { folders_on_drive }, "opportunity_drive.copy_remove" => -> { folders_on_drive },
    "opportunity_drive.close" => -> { closings_on_drive }, "opportunity_drive.reopen" => -> { closings_on_drive }, "opportunity_drive.later" => -> { closings_on_drive }, "opportunity_drive.bring_back" => -> { closings_on_drive },
    "opportunity_drive.rename" => -> { renames_on_drive }, "opportunity_drive.rename_back" => -> { renames_on_drive }, "opportunity_drive.rename_over" => -> { renames_on_drive },
    "opportunity_drive.leave_line" => -> { lines_on_drive }, "opportunity_drive.bring_line_back" => -> { lines_on_drive },
    "opportunity_drive.sync" => -> { folders_on_drive }, "opportunity_drive.sync_stop" => -> { folders_on_drive && let_the_rounds },
    "opportunity_drive.show" => -> { folders_on_drive }, "opportunity_drive.root" => -> { extensions(:opportunity_drive).turn_on unless Brain::Extensions.on?("opportunity_drive") },
    # The report the examples name (P7-02): one Brain made, of the whole.
    **%w[ reports.comment reports.show ].index_with { -> { a_report } },
    "settings.profile_apply" => -> { proposed_profile },
    "settings.profile_discard" => -> { proposed_profile },
    "settings.profile_propose" => -> { Profile.current.revise(name: "Você (demo)", role: "sócio-padeiro") },
    "settings.source_add" => -> { turn_on "slack" },
    # A read is reported for a listed source of an extension that is on (P4-07): the bakery's Slack channel.
    "sources.report" => -> { slack_source },
    # The fetch runs while git_repos is on (P4-07 part B), over a repository the demo does not follow: a real clone of a
    # bare remote in a temporary folder, so the first fetch reads it whole and records it.
    "sources.repos_fetch" => -> { Extension.turn_on("git_repos"); followed_clone },
    # Reflect and the mental models run in full mode only (P5-07), on the fake Hindsight; a page and a refresh need the
    # catalog synced first.
    "memory.reflect" => -> { full_memory }, "memory.models_list" => -> { full_memory }, "memory.models_sync" => -> { full_memory },
    "memory.mental_models_set" => -> { full_memory }, "memory.model_show" => -> { full_memory(synced: true) }, "memory.models_refresh" => -> { full_memory(synced: true) },
    # The memory server's update (P5-10h): its example takes nothing, but it starts only where there is one to make.
    "memory.update" => -> { an_update_to_make }
  }.freeze

  # A body other than the command's own example, for a command whose example names something only the owner's machine
  # has: the repository's folder, a clone made for the test.
  BODIES = {
    "settings.repository_add" => -> { { "path" => clone_folder("forno-e-farinha") } },
    # The drop's two (P3-12c): a file of its own on this machine, which the copy captures and the move takes away.
    "inbox.capture" => -> { { paths: [ sample_file("amostra-captura.txt") ] } },
    "inbox.move" => -> { { paths: [ sample_file("amostra-movimento.txt") ] } },
    "doors.export_send" => -> { { digest: Export.last.drive.digest } },
    # A package's change names the record alone in its example, and changes nothing (P7-01c).
    "reports.comment" => -> { { code: "REL-0001", comentario: "A obra começa em janeiro." } },
    # A change names the plan as he saw it, and a block goes where he works.
    "focus.move" => -> { shown_block.merge("end" => (shown_block["end"].to_time - 15.minutes).strftime("%H:%M")) }, "focus.take_out" => -> { shown_block.slice("plan", "block", "seal") },
    "focus.apply" => -> { sends_to_the_calendar[:apply] }, "focus.remove" => -> { sends_to_the_calendar[:remove] },
    "opportunity_drive.make" => -> { folders_on_drive[:make] }, "opportunity_drive.remove" => -> { folders_on_drive[:remove] },
    "opportunity_drive.page_make" => -> { folders_on_drive[:page_make] }, "opportunity_drive.page_sync" => -> { folders_on_drive[:page_sync] }, "opportunity_drive.page_add_rows" => -> { folders_on_drive[:page_add_rows] }, "opportunity_drive.page_suggest" => -> { folders_on_drive[:page_suggest] }, "opportunity_drive.page_remove" => -> { folders_on_drive[:page_remove] },
    "opportunity_drive.copy_make" => -> { folders_on_drive[:copy_make] }, "opportunity_drive.copy_remove" => -> { folders_on_drive[:copy_remove] },
    "opportunity_drive.close" => -> { closings_on_drive[:close] }, "opportunity_drive.reopen" => -> { closings_on_drive[:reopen] },
    "opportunity_drive.later" => -> { closings_on_drive[:later] }, "opportunity_drive.bring_back" => -> { closings_on_drive[:bring_back] },
    "opportunity_drive.rename" => -> { renames_on_drive[:rename] }, "opportunity_drive.rename_back" => -> { renames_on_drive[:rename_back] },
    "opportunity_drive.rename_over" => -> { renames_on_drive[:rename_over] },
    "opportunity_drive.leave_line" => -> { lines_on_drive[:leave_line] }, "opportunity_drive.bring_line_back" => -> { lines_on_drive[:bring_line_back] }
  }.freeze

  # The official extensions with commands to serve, from the registry: a new one is asked the day it is there. The tests' own stay out.
  def self.extensions
    Brain::Extensions.registry.entries(:command).select { it.attributes[:with] }.map(&:extension).uniq.select { Rails.root.join("extensions", it).directory? }.sort
  end

  private
    def a_report
      return if ExtensionRecord.exists?(code: "REL-0001")

      type = Brain::Extensions.registry.package("reports").types.sole
      Brain::Extensions.run("reports.generate") { ExtensionRecord.generate(type, { "tipo" => "retrato" }) }
    end

    # Every command there is to call is in the catalog.
    def serve_every_command
      acting_as(:owner) { CatalogSamples.extensions.each { Extension.turn_on(it) } }
    end

    def example_for(entry)
      (body = BODIES[entry.name]) ? instance_exec(&body) : entry.example
    end

    # What the owner answers a gated command's gate with (P3-04): the ticket of the dialog his page gets for the same
    # call, the typed "ok" and a reason. Every gated command takes them; test/integration/gates_test.rb tries each
    # refused without them.
    # The gate's two posts answer on the same payload: the ticket is minted from the body the act will carry, which
    # for a command whose example names this machine's things is the test's own sample (P3-12c).
    # `always: false` is for a sweep with things off, where a command may refuse before its gate: there is no answer to give then.
    def gate_answer(entry, always: true)
      process entry.verb.downcase.to_sym, path_for(entry), params: example_for(entry), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
      return {} unless always || response.status == 422

      assert_response :unprocessable_content, "#{entry.name}: the gate's dialog"
      ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
      # A batch's dialog carries one ticket per item (P3-08), each under its code.
      tickets = response.body.scan(/name="gate\[tickets\]\[([^\]]+)\]" value="([^"]+)"/).to_h

      { gate: { ticket:, tickets:, typed: Gate::TYPED_CONSENT }.compact_blank }.tap { it[:reason] = "conferido com o dono" if Gate::REASONED.include?(entry.gate) }
    end

    def shown_block = Focus::MoveBlock.form_values("plan" => Focus::Plan.proposed.code, "block" => Focus::Plan.proposed.blocks.first.number)

    # A file on this machine for a drop's example, with bytes of its own. One per name for the whole test: the gate's
    # two posts must name the very same file (the ticket binds it), so the example cannot make a new one on each call.
    def sample_file(name)
      (@sample_files ||= {})[name] ||= drop_file(drop_folder.join(name)).to_s
    end

    # An original in the inbox whose artifact is written, waiting to be marked processed.
    def summarized_original
      Original.snapshot(key: "slack-entregas", content: "sonia-demo: a nota fiscal da farinha chegou.").tap do |original|
        Artifact.write(original:, kind: "conector", title: "Slack: a nota da farinha", prov: "doc", source: original.code)
      end
    end

    def path_for(entry)
      prepare(entry)
      entry.path.gsub(/:(\w+)/) { sample(entry, $1) }
    end

    def prepare(entry)
      if (setup = SETUPS[entry.name]) && !(@prepared ||= Set.new).include?(entry.name)
        @prepared << entry.name
        acting_as(:owner) { instance_exec(&setup) }
      end
    end

    def no_release = stub_request(:get, Update::Source::DEFAULT_URL).to_return(body: "[]")

    # A native extension's row, on, whose code is not in this process.
    def native_sample
      Extension.find_or_create_by!(name: "forno_painel") { it.kind, it.version, it.source = Extension::Native::KIND, "1.0.0", Brain::NativeExtensions::FOLDER }
        .tap { it.update_columns(enabled: true) }.name
    end

    def proposed_profile
      profile = Profile.current
      profile.revise(name: "Você (demo)", role: "sócio-padeiro") if profile.new_record?
      profile.proposal ? profile : profile.propose(about: "Respondo pela abertura do segundo ponto (#{@prepared.size}).", prov: "doc", source: "SRC-0901")
    end

    # With Google's Docs door on, both his acts, whoever speaks in the test. A relay's send names what he was shown (Export::Drive#digest).
    def export_to_drive
      acting_as(:owner) do
        Extension.turn_on("google") unless Brain::Extensions.on?("google")
        DoorSetting.of(%w[ docs ]).sole.then { it.turn_on unless it.open? }
        Export.write(kind: "goal", subject: "GOAL-91", drive: "https://drive.google.com/drive/folders/1PastaDaPadaria_demo")
      end
    end

    # A plan on his calendar with a block moved since, so there is something to put and something to take out: each send's body, with
    # the digest an agent names. The agent and the calendar are fake, and work only here (FakeCalendar).
    def sends_to_the_calendar
      @sends_to_the_calendar ||= acting_as(:owner) do
        CalendarApart.new(self, @harness_machine).open_the_calendar
        plan = Focus::Plan.make
        Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "focus.apply" }.call("code" => plan.code, "seal" => plan.digest) }
        Run.where(kind: "calendar_send").sole.execute_now
        block = plan.reload.blocks.first
        plan.move(block.number, seal: plan.digest, starts_at: block.starts_at + 15.minutes, ends_at: block.ends_at)

        { apply: { code: plan.code, seal: plan.digest, digest: Focus::Delivery.putting(plan).digest }, remove: { code: plan.code, digest: Focus::Delivery.taking(plan).digest } }
      end
    end

    # One opportunity's folder on the fake Drive with the one-pager and the copy of a document in it, by a yes of his to each, and another's folder to make: each send's body, with
    # the digest an agent names.
    def folders_on_drive
      @folders_on_drive ||= acting_as(:owner) do
        drain_sends
        a_drive_apart
        page = { code: "OPP-0091", detail: "Um caderno de encomendas no balcão." }
        copies = %w[ SRC-0902 SRC-0903 ].map { { code: "OPP-0091", original: it } }
        copies.each { DocLink.link(target: it[:code], kind: "fonte", ref: it[:original]) }
        # Written by a Brain that did not have one of the rows, for there to be one to add.
        a_drive_apart.without_the_rows("evolucao") { [ [ "make", page.slice(:code) ], [ "page_make", page ], [ "copy_make", copies.first ] ].each { |act, body| sent_to_the_drive(act, body) } }
        one_pager = OpportunityDrive::Entry.find!("OPP-0091").one_pager
        papers = OpportunityDrive::Entry.find!("OPP-0091").copies

        { page_make: { **page, digest: one_pager.making(page[:detail]).digest }, page_sync: { code: "OPP-0091", digest: one_pager.syncing.digest }, page_add_rows: { code: "OPP-0091", digest: one_pager.adding.digest },
          page_suggest: { code: "OPP-0091", detail: "Reservar o forno às sextas.", digest: one_pager.suggesting("Reservar o forno às sextas.").digest }, page_remove: { code: "OPP-0091", digest: one_pager.removing.digest },
          copy_make: { **copies.last, digest: papers.making("SRC-0903").digest }, copy_remove: { **copies.first, digest: papers.removing("SRC-0902").digest },
          make: { code: "OPP-0092", digest: OpportunityDrive::Entry.find!("OPP-0092").making.digest }, remove: { code: "OPP-0091", digest: OpportunityDrive::Entry.find!("OPP-0091").removing.digest } }
      end
    end

    # The folders of opportunities that ended: one that waits to be closed, one he put aside, one with [Done] in its name and one in the trash.
    def closings_on_drive
      @closings_on_drive ||= acting_as(:owner) do
        drain_sends
        a_drive_apart
        closings_made
      end
    end

    # Three folders whose titles changed (P6-06i): one that still has the name of before, one that has the new one, and one that somebody named.
    def renames_on_drive
      @renames_on_drive ||= acting_as(:owner) do
        drain_sends
        a_drive_apart
        waits, renamed, his = %w[ Panetone Colomba Rosca ].map do |title|
          opportunity = Opportunities::Opportunity.add(title:, area: "atendimento")
          sent_to_the_drive("make", { code: opportunity.code })
          opportunity.rename("#{title} de encomenda")
          { code: opportunity.code }
        end
        a_drive_apart.named_by_somebody("#{his[:code]}: a da Marina", his[:code])
        [ renamed, his ].each { sent_to_the_drive("rename", { **it, digest: OpportunityDrive::Entry.find!(it[:code]).to_rename.digest }) }

        { rename: [ waits, :to_rename ], rename_back: [ renamed, :to_rename_back ], rename_over: [ his, :to_rename_over ] }
          .transform_values { |body, plan| { **body, digest: OpportunityDrive::Entry.find!(body[:code]).public_send(plan).digest } }
      end
    end

    # A one-pager with two lines somebody edited (P6-06j): one he is asked about, and one he left as it is.
    def lines_on_drive
      @lines_on_drive ||= acting_as(:owner) do
        drain_sends
        a_drive_apart
        code = Opportunities::Opportunity.add(title: "Broa de milho", area: "atendimento", problem: "acaba cedo", suggestion: "assar duas vezes").code
        sent_to_the_drive("make", { code: })
        sent_to_the_drive("page_make", { code:, detail: "Uma fornada a mais." })
        doc = a_drive_apart.docs.values.find { it["name"].include?(code) }["body"]
        %w[ problema sugestao ].each { doc.type_in("brain:#{it}", "MEU ") }
        sent_to_the_drive("page_sync", { code: })
        asked, left = OpportunityDrive::Entry.find!(code).one_pager.asked.map { { code:, line: it.row, digest: it.digest } }
        sent_to_the_drive("leave_line", left, runs: false)

        { leave_line: asked, bring_line_back: left.except(:digest) }
      end
    end

    def a_drive_apart = @a_drive_apart ||= CopiesApart.new(self, @harness_machine).tap(&:open_the_drive)

    def closings_made
      waits, aside, done, binned = { "Vitrine nova" => "descartada", "Clube do pão" => "descartada", "Cartão fidelidade" => "entregue", "Food truck" => "descartada" }.map do |title, status|
        opportunity = Opportunities::Opportunity.add(title:, area: "atendimento")
        sent_to_the_drive("make", { code: opportunity.code })
        opportunity.change_status(status, reason: "ficou decidido na reunião")
        { code: opportunity.code }
      end
      sent_to_the_drive("close", done)
      2.times { sent_to_the_drive("close", binned) }
      sent_to_the_drive("later", aside, runs: false)

      { close: { **waits, digest: OpportunityDrive::Entry.find!(waits[:code]).to_close.digest }, reopen: { **done, digest: OpportunityDrive::Entry.find!(done[:code]).to_reopen.digest }, later: waits, bring_back: aside }
    end

    def sent_to_the_drive(act, body, runs: true)
      Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "opportunity_drive.#{act}" }.call(body.stringify_keys) }
      Run.order(:id).last.execute_now if runs
    end

    # One send at a time, and a queued job never runs in tests: a walk of the commands takes the last one out before the next.
    def drain_sends
      acting_as(:owner) { Run.where(kind: %w[ calendar_send folder_send page_send copy_send ], status: Run::STATUSES.values_at(:queued, :running)).find_each(&:cancel) }
    end

    # His one yes to the folders a round makes, for there to be one to take back: a walk of the commands may have given it already.
    def let_the_rounds
      return if Approval.standing.exists?

      acting_as(:owner) { Current.set(via: "ui") { ExtensionCommand.served.find { it.name == "opportunity_drive.sync" }.call({}) } }
    end

    def followed_clone
      folder = File.join(File.realpath(Dir.mktmpdir("repo-amostra")), "forno-site-demo")
      remote_with_clone(folder)
      Repository.add(path: folder)
    end

    # A Slack channel of the bakery on Fontes, with the slack extension on.
    def slack_source(key = "slack-forno-e-farinha")
      turn_on "slack"
      Source.find_by(kind: "slack", key:) || Source.add(kind: "slack", key:, window: "2d")
    end

    # The record's param, made once for the test that asks for it.
    def sample(entry, param)
      made = SAMPLES.fetch(entry.name) { flunk "#{entry.name}'s path names :#{param}: add a sample to CatalogSamples::SAMPLES" }
      (@samples ||= {})[entry.name] ||= made.respond_to?(:call) ? acting_as(:owner) { instance_exec(&made) } : made
      @samples[entry.name].fetch(param.to_sym)
    end
end
