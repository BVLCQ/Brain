require "test_helper"

# What is beside the databases and decides what runs (ADR-0025 item 28): the native extensions' boot file and the agents' allow
# rules follow the rows of the Brain that is live, there and back, once the restore is told.
class Backup::Restore::BesideTest < ActiveSupport::TestCase
  include Restoring, NativeFixtures

  setup do
    @native_dir, Brain::NativeExtensions.data_dir = Brain::NativeExtensions.data_dir, data
    %w[ forno_painel forno_migra ].each { place_native(it) }
    @harness = harnesses(:claude_code)
  end

  teardown { Brain::NativeExtensions.data_dir = @native_dir }

  test "a copy without them, and back: the start loads nothing native, and the file is what the rows say, with one restart" do
    copy, without = other_copy, another_brain
    developer_mode_on
    %w[ forno_painel forno_migra ].each { |name| acting_as(:owner) { Extension::Natives.turn_on(name) } }
    today, @restarts = another_brain, 0

    restore(copy)
    assert_equal [ [], %w[ forno_migra forno_painel ] ], native_state.read.then { [ it["on"], it["restore"]["names"].sort ] }, "as the Brain it may go back to had it"
    comes_up without, after: today
    assert_equal [ [], %w[ forno_migra forno_painel ] ], native_state.read.then { [ it["on"], it["restore"]["names"].sort ] }, "still, as it is not told"
    Extension::NativesJob.perform_now
    assert_empty native_state.on, "and nothing comes back before that"
    told
    assert_equal [ false, [], nil ], native_state.read.values_at("developer_mode", "on", "restore")
    assert_equal 0, @restarts, "nothing changed for this Brain, so it does not start again"

    restored = another_brain
    go_back
    comes_up today, after: restored
    told
    assert_equal [ true, %w[ forno_migra forno_painel ], nil ], native_state.read.then { [ it["developer_mode"], it["on"].sort, it["restore"] ] }
    assert_equal [ true, true, true ], [ Preference.current.developer_mode, *Extension.native.pluck(:enabled) ]
    assert_equal 1, @restarts
  end

  test "one on today and off in the copy never runs, and one on in both comes back with its check" do
    developer_mode_on
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    copy, both = other_copy, another_brain
    acting_as(:owner) { Extension::Natives.turn_on("forno_migra") }
    today = another_brain
    @checks.clear
    restore(copy)
    comes_up both, after: today
    Extension::NativesJob.perform_now
    assert_empty native_state.on, "not before it is told, though its row is on"
    told
    assert_equal [ "forno_painel" ], native_state.on
    Extension::NativesJob.perform_now
    assert Extension.find_by!(name: "forno_painel").enabled, "a second look before Brain starts again does not turn it off"
    assert_equal [ %w[ enable forno_painel ] ], @checks.map { it.first(2) }
    assert_equal "a extensão “Painel do forno”", Backup::Restore::Openings.lines("extension:forno_painel" => nil).sole.to_s, "by its own name with its code not loaded"
  end

  test "what he turns on before the restore is told is in his Brain at once, and in the file only once it is told" do
    copy, without = other_copy, another_brain
    restore(copy)
    comes_up without, after: without
    before = native_state.read
    developer_mode_on
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    assert_equal before, native_state.read, "the switch may still go back to a Brain that has it off"
    told
    assert_equal [ true, [ "forno_painel" ] ], native_state.read.values_at("developer_mode", "on")
  end

  test "when the restored Brain does not hold, today's comes back with its own" do
    copy = other_copy
    developer_mode_on
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    @installation.service.define_singleton_method(:restart) { installation.log << :restart; self.running = installation.log.count(:restart) > 1 }
    assert_equal "rolled_back", restore(copy)["status"]
    told
    assert_equal [ [ "forno_painel" ], true ], [ native_state.on, Extension.find_by!(name: "forno_painel").enabled ]
  end

  test "a rule taken back since the copy stays back; one granted since is set aside, and comes back with the Brain that granted it" do
    old = grant("Read")
    @harness.rules_file.add("Glob") # by his own hand: no question knows of it
    since = -> { in_person { Question.find(old.id).retract_answer(reason: "não mais") }; grant("Grep") }
    today, restored = another_brain(&since), nil
    assert_equal %w[ Glob Grep ], @harness.allow_rules
    ApplicationRecord.transaction(requires_new: true) do
      2.times { follow today }
      assert_equal %w[ Glob ], @harness.allow_rules
      assert_equal [ "descartada", nil ], old.reload.then { [ it.status, it.answer ] }
      restored = another_brain
      raise ActiveRecord::Rollback
    end

    later = with_the_files_as_they_are(&since)
    follow restored, back: true
    assert_equal %w[ Glob Grep ], @harness.allow_rules.sort
    in_person { later.retract_answer(reason: "não mais") }
    assert_equal %w[ Glob ], @harness.allow_rules
  end

  test "a rule set aside and granted again there is that Brain's: taken out by hand, it does not come back on the way back" do
    today = with_the_files_as_they_are { another_brain { grant("Grep") } }
    @harness.rules_file.add("Grep")
    follow today
    assert_empty @harness.allow_rules
    @harness.rules_file.write([ "Glob" ])
    restored = another_brain { grant("Grep") }
    assert_equal %w[ Glob Grep ], @harness.allow_rules
    File.write(@harness.rules_file.path, "Glob\n")

    ApplicationRecord.transaction(requires_new: true) do
      with_the_files_as_they_are { grant("Grep") } # today's own rows
      follow restored, back: true
      assert_equal %w[ Glob ], @harness.allow_rules
      raise ActiveRecord::Rollback
    end
  end

  test "a cut between the two files loses no rule, there or back" do
    file = @harness.rules_file
    [ [ [ "Read" ], [], [ "Read" ] ], [ [], [ "Read" ], [] ] ].each do |start, granted, known|
      file.write([ "Read" ])
      file.follow(granted: [], known: [ "Read" ]) if start.empty?
      home = Harness::Home.instance_method(:write)
      [ 1, 2 ].each do |cut|
        writes = 0
        Harness::Home.define_method(:write) { |*args, **options| (writes += 1) > cut ? raise(Harness::Refused.new(:home)) : home.bind_call(self, *args, **options) }
        assert_raises(Harness::Refused) { file.follow(granted:, known:) } if cut == 1
        file.follow(granted:, known:) rescue Harness::Refused
      ensure
        Harness::Home.define_method(:write, home)
        assert_includes files_now.values.flatten, "Read", "cut after #{cut}"
      end
      file.follow(granted:, known:)
      assert_equal granted, file.read
    end
  end

  test "a line he wrote by hand and also granted since stays his, and one he withdrew on Agentes since stays withdrawn" do
    @harness.rules_file.write([ "Glob" ])
    today = another_brain { grant("Glob") }
    follow today
    assert_equal %w[ Glob ], @harness.allow_rules
    assert_empty Backup::Restore::Closing.last.particulars["stays_off"]

    read = grant("Read").tap { it.update!(status: "aplicada") } # which no answer can take back any more
    today = another_brain { in_person { @harness.withdraw_rule("Read") } } # which takes it out of the file too
    follow today
    assert_equal %w[ Glob ], @harness.allow_rules
    assert_equal "descartada", read.reload.status
    assert_equal [ "rule:claude-code/Read" ], Backup::Restore::Closing.last.particulars["stays_off"].keys
  end

  test "a permission the agent's file lost there is not said to come back, and does not: the gate reads the files too" do
    today = with_the_files_as_they_are { another_brain { grant("Grep") } }
    @harness.rules_file.add("Grep")
    follow today
    restored = another_brain
    become_today = -> { with_the_files_as_they_are { grant("Grep") } }
    back = -> { Backup::Restore::Side.at(restored) { |left| Backup::Restore::Openings.new(Backup::Restore::Side.live.remember, left.remember, back: true).tap(&:rows) } }

    ApplicationRecord.transaction(requires_new: true) do
      become_today.call
      assert_equal [ "rule:claude-code/Grep" ], back.call.comes_on.keys
      @harness.rules_file.tap(&:delete_aside).delete # as Desconectar does
      assert_equal [ [], [ "rule:claude-code/Grep" ] ], [ back.call.comes_on.keys, back.call.stays_off.keys ]
      follow restored, back: true
      assert_empty @harness.allow_rules
      assert_empty Backup::Restore::Side.live.openings.keys.grep(/rule/), "and the answer does not say otherwise"
      raise ActiveRecord::Rollback
    end
  end

  test "one he took out of the file by hand, on in both by the answers, is off today and stays so" do
    grant("Read")
    copy = with_the_files_as_they_are { another_brain }
    @harness.rules_file.write([])
    openings = Backup::Restore::Side.at(copy) { |other| Backup::Restore::Openings.new(other.remember, Backup::Restore::Side.live.remember, back: false).tap(&:rows) }
    assert_equal [ [ "rule:claude-code/Read" ], [] ], [ openings.stays_off.keys, openings.goes_off.keys ]
  end

  test "an answer that came back without its permission grants nothing" do
    question = grant("Read")
    assert_equal [ "rule:claude-code/Read" ], Backup::Restore::Side.live.openings.keys.grep(/rule/)
    # The undo of a retraction that found the rule withdrawn already (#138): answered again, with no rule.
    Event.create!(action: "question_answered", eventable: question, particulars: { answer: question.answer, free: false }, prov: "declarado", source: "x", occurred_on: Date.current, presence: "owner", actor_kind: "owner")
    assert_empty Backup::Restore::Side.live.openings.keys.grep(/rule/)
  end

  test "Brain starts again for them only once no run and no move of a file is under way" do
    developer_mode_on
    acting_as(:owner) { Extension::Natives.turn_on("forno_painel") }
    copy, today = other_copy, another_brain
    restore(copy)
    comes_up today, after: today
    @restarts = 0
    first_start
    run = Run.create!(kind: "backup", status: "rodando", presence: "owner", actor_kind: "owner")
    Run::Lock.hold(run) { 2.times { Extension::NativesJob.perform_now } }
    run.update!(status: "cancelado")
    Run::Lock.hold(run) { Extension::NativesJob.perform_now }
    run.update!(status: "rodando")
    assert_equal [ [], 0, true ], [ native_state.on, @restarts, Extension.find_by!(name: "forno_painel").enabled ]

    lock = data.join(Brain::Updater::Restore::Moves::LOCKS).tap(&:mkpath).join("ab12")
    File.open(lock, File::RDWR | File::CREAT) { |held| held.flock(File::LOCK_EX); Extension::NativesJob.perform_now }
    assert_equal 0, @restarts
    Extension::NativesJob.perform_now
    assert_equal [ [ "forno_painel" ], 1 ], [ native_state.on, @restarts ], "a run that says it is running, and that nobody has, holds nothing back"
  end

  test "a restore waits for a canceled copy whose step is still writing, and goes ahead once it ends" do
    copy = other_copy
    writing = acting_as(:owner) { Run.start(:backup, arguments: { token: "a1", why: "pedido", folder: folder.to_s }).tap(&:cancel) }
    start = -> { in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) } }

    Run::Lock.hold(writing) do
      assert_equal I18n.t("restores.refusals.copying"), assert_raises(Brain::Error::Validation, &start).message
      assert_nil Backup::Restore.job.read
      assert_empty Event.where(action: "restore_started")
    end
    start.call
    assert_equal 1, Event.where(action: "restore_started").count
  end

  test "a restore waits for the import of a Brain 2, and goes ahead once it ends" do
    copy = other_copy
    importing = acting_as(:owner) { Run.create!(kind: Brain2::Import::KIND, arguments: {}, presence: "owner", actor_kind: "user") }
    start = -> { in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) } }

    assert_equal I18n.t("restores.refusals.importing"), assert_raises(Brain::Error::Validation, &start).message
    assert_nil Backup::Restore.job.read
    importing.update!(status: Run::STATUSES[:canceled])
    start.call
    assert_equal 1, Event.where(action: "restore_started").count
  end

  # A Doc written on Drive, or an event in his calendar, would be known to the Brain that leaves alone, and the one that comes
  # would make another.
  test "a restore waits for a send to Drive or to his calendar that is still at work, and for a round that takes events out of it, and goes ahead once it ends" do
    copy = other_copy
    start = -> { in_person { Backup::Restore.from_copy(copy.name, by: Backup::InPerson.now) } }

    %i[ export_send calendar_send folder_send page_send copy_send ].each do |kind|
      sending = acting_as(:owner) { Run.start(kind) }
      assert_equal I18n.t("restores.refusals.sending"), assert_raises(Brain::Error::Validation, &start).message
      assert_nil Backup::Restore.job.read
      acting_as(:owner) { sending.cancel }
    end

    round = Run.create!(kind: "auto_sync", status: "rodando", presence: "owner", actor_kind: "owner")
    round.steps.create!(key: "focus", label: "Foco", position: 0, state: "rodando")
    calendar = Original::MoveLock.take(Doors::Calendar::Sending::LOCK)
    Run::Lock.hold(round) { assert_equal "O Auto-sync está tirando da agenda blocos de tarefas fechadas: espere ele terminar para restaurar.", assert_raises(Brain::Error::Validation, &start).message }
    assert_nil Backup::Restore.job.read
    calendar.release

    start.call
    assert_equal 1, Event.where(action: "restore_started").count
  end

  test "a rule set aside and taken back meanwhile does not come back, and a file that cannot be written stops nothing" do
    file = @harness.rules_file
    file.add("Read")
    file.follow(granted: [], known: [ "Read" ])
    assert_empty file.read
    file.remove("Read")
    file.follow(granted: [ "Read" ], known: [])
    assert_empty file.read

    grant("Read")
    File.unlink(file.path)
    File.symlink("/dev/null", file.path)
    assert_nothing_raised { follow another_brain }
  end

  private
    # The first start on the Brain of a file, after one that left.
    def comes_up(arriving, after:)
      FileUtils.cp(after, restores.join("kept-#{Backup::Restore.job.read["id"]}", "storage", primary))
      become arriving
      Backup::Restore.arrive
    end

    def told
      first_start
      5.times { perform_enqueued_jobs(only: Extension::NativesJob) }
    end

    def follow(left, back: false)
      switched_from(left, back:).then { |state| Backup::Restore::Closing.settle(state); Backup::Restore::Beside.follow(state) }
    end

    def files_now = Dir[File.join(Harness::RulesFile.folder(@harness_machine.home), "*.rules*")].to_h { [ File.basename(it), File.read(it).split ] }

    def grant(tool)
      run = Run.create!(kind: "question_resume", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "harness" => @harness.id, "question" => "ASK-1" })
      Question.record_denials([ Harness::AllowRule::Denial.new(tool:, detail: nil) ], run:).sole.tap { |question| in_person { question.respond(answer: "liberar sempre") } }
    end
end
