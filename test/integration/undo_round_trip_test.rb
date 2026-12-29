require "test_helper"
require "support/login_service"

# Every inverse there is, there and back (E-11, D-07, ADR-0002): each command that writes makes its own example on the owner's
# page, what the toast then offers is undone, and the undo is undone. Undone, every row of the database is what it was before;
# redone, what the command left. An act no example reaches has a row in ACTS.
#
# The list is the catalog's and the declarations' (Eventable.acts): a new command and a new act with an undo are walked the day
# they are born, or this fails naming them. What an undo leaves different is in STAYS, UNCOMPARED and COLUMNS with its reason,
# and an entry nothing needs any more fails too.
class UndoRoundTripTest < ActionDispatch::IntegrationTest
  include CatalogSamples

  # What was added is never deleted: its undo ends it, and says so (ADR-0002). One line per record, and how it ends.
  STAYS = {
    "tasks" => ->(row) { row["status"] == "descartada" }, "decisions" => ->(row) { row["superseded_on"] && row["supersede_reason"] == "desfeito" },
    "originals" => ->(row) { row["status"] == "descartado" }, "deliverables" => ->(row) { row["state"] == "cancelado" },
    "proposals" => ->(row) { row["status"] == "obsoleta" }, "questions" => ->(row) { row["status"] == "descartada" },
    "exports" => ->(row) { row["status"] == "desfeito" }, "runs" => ->(row) { row["status"] == "cancelado" },
    "focus_plans" => ->(row) { row["status"] == "retirado" }, "processes_processes" => ->(row) { row["status"] == "aposentado" },
    "opportunities_opportunities" => ->(row) { row["status"] == "descartada" }, "access_tokens" => ->(row) { row["revoked_at"] },
    # Brain 2's line that a block came back from the task that stayed: it tells what happened, and is no state to give back.
    "task_notes" => ->(row) { row["author"] == "system" && row["body"].end_with?("(unificação desfeita)") },
    # A settings' row is born with the first change, and says after the undo what no row says.
    "door_settings" => ->(row) { row["enabled"] == 0 },
    "preferences" => ->(row) { row.values_at("theme", "developer_mode", "number_keys") == [ "auto", 0, "{}" ] && AutoSync::Settings.new(JSON.parse(row["auto_sync"])).state == AutoSync::Settings.new({}).state }
  }.freeze

  UNCOMPARED = {
    "events" => "the history, which only grows", "approvals" => "a yes is kept, spent or withdrawn", "plan_changes" => "the plan's own history, which only grows",
    "search_records" => "written from the records", "egress_entries" => "what left the machine, which only grows", "id_sequences" => "a code is never given twice",
    "active_storage_blobs" => "the original's file, which stays with it", "active_storage_attachments" => "the original's file, which stays with it",
    "schema_migrations" => "Rails' own", "ar_internal_metadata" => "Rails' own"
  }.freeze

  # Written again when they come back, so under another id.
  NO_ID = %w[ artifact_people closures duplicate_pairs involvements person_aliases progress_declarations task_blocks task_notes ].freeze
  # The name a conversation had before its last one, which the undo of a rename changes as well; and when a token was last read.
  COLUMNS = { "conversations" => %w[ previous_title ], "access_tokens" => %w[ last_used_at ] }.freeze

  # The undo of a merge opens the duplicate again, and the undo of a close opens again the proposal it settled: the redo of the
  # first of these does the rest itself.
  REDONE_ALONE = %w[ task_unmerged task_reopened ].freeze

  # Undone, and that is not undone: its own declaration says why, or that a job has no way back from cancelled.
  ONCE = %w[ access_token_issued preference_developer_mode_enabled run_launched ].freeze

  # The commands whose word in the catalog and whose toast differ, with why. Every other one with an inverse offers Desfazer, and
  # every other one with none does not.
  TOAST = {
    "events.undo" => "a redo is the drawer's, on the undo's own line",
    "focus.apply" => "what is on his calendar comes out by a send of its own, with his yes", "focus.remove" => "what left his calendar goes back by a send of its own, with his yes",
    "opportunity_drive.make" => "the folder comes out by a send of its own, with his yes", "opportunity_drive.remove" => "the folder goes back by a send of its own, with his yes",
    "opportunity_drive.copy_make" => "the copy comes out by a send of its own, with his yes", "opportunity_drive.copy_remove" => "the copy goes back by a send of its own, with his yes to its text",
    "opportunity_drive.close" => "the closing comes back by a send of its own, with his yes, or by his own hand in Drive's trash", "opportunity_drive.reopen" => "the folder is closed again by a send of its own, with his yes",
    "opportunity_drive.rename" => "the name of before comes back by a send of its own", "opportunity_drive.rename_over" => "the same, to the name somebody gave", "opportunity_drive.rename_back" => "the new name is offered again, by a send of its own",
    "opportunity_drive.page_make" => "the one-pager comes out by a send of its own, with his yes", "opportunity_drive.page_remove" => "the one-pager goes back by a send of its own, with his yes to its text",
    "opportunity_drive.sync" => "Parar, on the page he lands on, takes the yes back", "opportunity_drive.sync_stop" => "the yes he took back is given again on its own sheet, by him in person",
    "memory.rebuild" => "it cancels the job that is still to run", "memory.update" => "it cancels the job that is still to run",
    "questions.resume" => "it cancels the job that is still to run, and takes his answer back"
  }.freeze

  # What a command's example needs before it, where CatalogSamples counts on the examples that ran earlier. A task that ends is
  # one he was doing, and another waits for it: an undo that only knew the default state would pass on a new one. The toast undoes
  # the note a close leaves on that other task by its own event; that the close alone, undone from the drawer, takes it off too is
  # Task::CloseableTest's.
  WORLD = {
    "actions.close" => -> { @samples = { "actions.close" => { task_id: doing_and_blocking(tasks(:das)) } } },
    "actions.drop" => -> { doing_and_blocking(tasks(:das)) }, "actions.merge" => -> { doing_and_blocking(tasks(:cardapio)) },
    "questions.retract_answer" => -> { questions(:empreiteiro).respond(answer: "caio-demo") },
    "settings.profile_update" => -> { Profile.current.revise(name: "Você (demo)") },
    "settings.auto_sync_time_remove" => -> { Preference.current.add_auto_sync_time("07:40") },
    "memory.sync" => -> { full_memory }, "memory.rebuild" => -> { full_memory },
    "settings.repository_remove" => -> { @samples = { "settings.repository_remove" => { id: Repository.add(path: clone_folder("amostra-tirar")).id } } }
  }.freeze

  # The acts no command's example records: what there must be before, and the act.
  ACTS = {
    "access_token_issued" => [ nil, -> { AccessToken.issue(name: "Codex", scopes: %w[ read ]) } ],
    "extension_disabled" => [ nil, -> { Extension.find_by!(name: "processes").turn_off } ],
    "extension_enabled" => [ -> { Extension.find_by!(name: "processes").turn_off }, -> { Extension.turn_on("processes") } ],
    "goal_export_folder_changed" => [ nil, -> { goals(:sem_sustos).change_export_folder(Dir.mktmpdir("contadora-demo")) } ],
    "original_reclassified" => [ nil, -> { originals(:manual_forno).reclassify(kind: "misc", reference: false) } ],
    "original_transcribed" => [ nil, -> { originals(:manual_forno).transcribe("O forno aquece em 40 minutos.") } ],
    "original_transcription_forgotten" => [ -> { originals(:manual_forno).transcribe("O forno aquece em 40 minutos.") }, -> { originals(:manual_forno).forget_transcription } ],
    "person_renamed" => [ nil, -> { Person.owner.be_called("Padeiro (demo)") } ],
    "preference_backup_changed" => [ nil, -> { Preference.current.change_backup(folder: Dir.mktmpdir("copias-demo"), weekday: 5, time: "20:00", keep: 4) } ],
    "preference_export_folder_changed" => [ nil, -> { Preference.current.change_export_folder(Dir.mktmpdir("contadora-demo")) } ],
    "preference_login_start_changed" => [ -> { @health_machine.login_start = LoginService.new(@health_machine.data_dir.join("home"), file: :on).login_start }, -> { Preference.current.set_login_start(false) } ],
    "project_progress_declared" => [ nil, -> { projects(:cardapio_natal).declare_progress(40) } ],
    "project_progress_retracted" => [ -> { projects(:cardapio_natal).declare_progress(40) }, -> { projects(:cardapio_natal).retract_progress } ],
    "proposal_evidenced" => [ nil, -> { Proposal.pending.first.write_evidence("Heitor-demo mandou a nota") } ],
    "proposal_superseded" => [ -> { Proposal.propose(kind: "fechar-acao", summary: "Fechar o cardápio?", target: tasks(:cardapio)) }, -> { tasks(:cardapio).close } ],
    "source_listed" => [ -> { DoorSetting.of([ "opportunity_drive" ]).sole.turn_on }, -> { Source.list_for_door("opportunity_drive", kind: "drive", key: "pasta-demo", extension: "opportunity_drive") } ],
    "task_blocked" => [ nil, -> { tasks(:forno).add_blocker(tasks(:das)) } ], "task_unblocked" => [ nil, -> { tasks(:forno_novo).remove_blocker(tasks(:orcamento_forno)) } ],
    "task_due_cleared" => [ nil, -> { tasks(:orcamento_forno).clear_due } ], "task_due_suggested" => [ -> { tasks(:orcamento_forno).clear_due }, -> { tasks(:orcamento_forno).suggest_due("2026-12-20", reason: "a obra começa em janeiro", prov: "observado", source: "SRC-0901") }, :agent ],
    "task_involved" => [ nil, -> { tasks(:forno).involve("heitor-demo") } ], "task_uninvolved" => [ nil, -> { tasks(:cardapio).uninvolve("marina-demo") } ],
    "task_note_removed" => [ nil, -> { tasks(:forno).remove_note(task_notes(:forno_rachadura)) } ]
  }.freeze

  # What needs an agent, a calendar, a package or a folder of its own to happen is walked by the test that has one.
  ELSEWHERE = {
    "approval_granted" => "test/integration/approval_undo_test.rb",
    "export_redone" => "test/models/export_test.rb", "export_refreshed" => "test/models/export/refresh_test.rb",
    **%w[ extension_record_moved extension_record_settled ].index_with { "test/models/extension_record_test.rb" },
    "extension_egress_allowed" => "test/models/extension/network_test.rb",
    "extension_installed" => "test/models/extension/installation_test.rb",
    "focus_removed" => "test/integration/focus_remove_closed_test.rb",
    "harness_connected" => "test/models/harness/connectable_test.rb", "harness_scopes_changed" => "test/models/harness/connectable_test.rb"
  }.freeze

  setup do
    CommandProbeStore.reset!
    serve_every_command
    freeze_time
    @seen, @used = Set.new, Set.new
  end

  test "undoes and redoes every command that writes and every act with an undo, and the records are what they were" do
    writes = Brain::Commands::Catalog.entries.reject { it.kind == "read" }
    faults = writes.partition { !door?(it) }.flatten.flat_map { |entry| apart_unless_door(entry) { command_trip(entry) }.map { "#{entry.name}: #{it}" } }
    by_example = @seen.dup
    faults += ACTS.flat_map { |action, row| apart { act_trip(action, *row) }.map { "#{action}: #{it}" } }

    assert_empty faults
    assert_equal ELSEWHERE.keys.sort, (inverses - @seen.to_a).sort, "an act with an undo that nothing walks: a row in ACTS (or one here that is walked now, or gone)"
    assert_empty ACTS.keys & by_example.to_a, "an example reaches these now: take their rows out"
    assert_empty ELSEWHERE.values.uniq.reject { Rails.root.join(it).read.include?("undo") }
    assert_empty [ *STAYS.keys, *NO_ID, *COLUMNS.keys, *ONCE, *TOAST.keys ] - @used.to_a, "no undo needs these any more: take them out"
    assert_empty UNCOMPARED.keys - connection.tables
  end

  private
    # The example, made as the owner's page makes it, or by JSON where there is no page, and what is offered to undo.
    def command_trip(entry)
      forget_the_last
      acting_as(:owner) { instance_exec(&WORLD[entry.name]) } if WORLD[entry.name]
      path = path_for(entry)
      body = entry.gate == "none" ? example_for(entry) : example_for(entry).merge(gate_answer(entry))
      token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read write ]) }.token if entry.declaration.agent_only?
      before, last = world, Event.maximum(:id).to_i

      if entry.ui == true
        process entry.verb.downcase, path, params: body
        offered = Array(flash[:undo])
      else
        process entry.verb.downcase, "#{path}.json", params: body.to_json, headers: { "Content-Type" => "application/json", "Authorization" => ("Bearer #{token}" if token) }.compact
        offered = undoable_since(last)
      end

      if response.client_error? || response.server_error?
        [ "answered #{response.status}: #{response.body.first(300)}" ]
      else
        toast_faults(entry, offered.any?) + (offered.any? ? there_and_back(before, Event.find(offered)) : [])
      end
    rescue Brain::Error => error
      [ "#{error.class}: #{error.message}" ]
    end

    def doing_and_blocking(task)
      task.edit(status: "fazendo") unless task.status == "fazendo"
      tasks(:forno).add_blocker(task)
      task.code
    end

    # `first` is what there must be before, as the owner; `act` is the act, by who does it.
    def act_trip(action, first, act, who = :owner)
      forget_the_last
      acting_as(:owner) { instance_exec(&first) } if first
      @fixture_cache = {}
      before, last = world, Event.maximum(:id).to_i
      acting_as(who) { instance_exec(&act) }
      events = Event.where(id: last.succ..).to_a

      events.map(&:action).include?(action) ? there_and_back(before, events) : [ "recorded #{events.map(&:action)}" ]
    rescue Brain::Error => error
      [ "#{error.class}: #{error.message}" ]
    end

    def there_and_back(before, events)
      after = world
      back = undo(events)
      faults = differences(before, world).map { "undone, #{it}" }

      if (once = events.map(&:action) & ONCE).any?
        @used.merge(once)
      else
        undo(REDONE_ALONE.filter_map { |action| back.find { it.action == action } }.first(1).presence || back)
        faults += differences(after, world).map { "redone, #{it}" }
      end

      faults
    end

    # A yes that was spent is not undone (Approval.spent), and the toast leaves it out.
    def undo(events)
      @seen.merge(events.map(&:action))
      acting_as(:owner) { Event.undo_together(events) }.reject { it.eventable_type == "Approval" }
    end

    def undoable_since(last)
      events = Event.where(id: last.succ..).where.not(eventable_type: "Approval").to_a
      states = Event.undo_states(events, ignoring: events.map(&:id))
      states.values.all?(:undoable) ? states.keys : []
    end

    def toast_faults(entry, offered)
      return [] if offered == entry.inverse.present?

      @used << entry.name
      TOAST.key?(entry.name) ? [] : [ offered ? "irreversible, and the toast offers Desfazer" : "undone by #{entry.inverse}, and the toast does not offer it" ]
    end

    # Each trip begins on the fixtures, whatever the one before it made and a rollback took back.
    def forget_the_last
      @prepared = @samples = @sample_files = @full_memory_synced = nil
      @fixture_cache = {}
      reset!
      get dev_session_path
    end

    def differences(was, is)
      was.keys.filter_map do |table|
        gone, came = was[table] - is[table], is[table] - was[table]
        next if gone.empty? && came.empty?

        came = came.reject { stays?(table, it, was) }
        if NO_ID.include?(table) || COLUMNS.key?(table)
          @used << table
          gone, came = [ gone, came ].map { |rows| rows.map { it.except(*("id" if NO_ID.include?(table)), *COLUMNS[table]) } }
          gone, came = gone - came, came - gone
        end

        "#{table}: #{gone.inspect} is now #{came.inspect}" if gone.any? || came.any?
      end
    end

    # Added, and ended by its undo; or a row of one that was.
    def stays?(table, row, was)
      new = ->(name, id) { was[name].none? { it["id"] == id } }
      return true if foreign_keys(table).any? { |column, to| row[column] && STAYS.key?(to) && new.(to, row[column]) }

      (STAYS.key?(table) && new.(table, row["id"]) && STAYS[table].call(row)).tap { @used << table if it }
    end

    def foreign_keys(table) = (@foreign_keys ||= {})[table] ||= connection.foreign_keys(table).map { [ it.column, it.to_table ] }

    # Every row, but for when it was written.
    def world
      @tables ||= connection.tables.reject { UNCOMPARED.key?(it) || it.start_with?("search_records_", "solid_") }

      connection.uncached { @tables.index_with { |table| connection.select_all("SELECT * FROM #{connection.quote_table_name(table)}").map { it.except("created_at", "updated_at") } } }
    end

    # An export commits its own row before it moves a file, so a door runs in no transaction of a test's, after the rest.
    def door?(entry) = entry.kind == "door" || entry.name.start_with?("doors.")

    def apart_unless_door(entry, &)
      return apart(&) unless door?(entry)

      yield.tap { drain_sends }
    end

    def apart
      result, queued = nil, enqueued_jobs.size
      Event.transaction(requires_new: true, joinable: false) { result = yield; raise ActiveRecord::Rollback }
      enqueued_jobs.slice!(queued..) # a job of a run that was taken back finds none
      @folders_on_drive = @closings_on_drive = @renames_on_drive = @a_drive_apart = @sends_to_the_calendar = nil # what an example put there was taken back with the rest
      result
    end

    def connection = ActiveRecord::Base.connection

    def inverses
      Rails.application.eager_load!

      ApplicationRecord.descendants.select { it.include?(Eventable) && it.name }
        .flat_map { |model| model.declared_acts.filter_map { |verb, act| "#{model.event_prefix}_#{verb}" if act.undo } }.uniq
    end
end
