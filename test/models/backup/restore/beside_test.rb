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
    assert_equal "a extensão Painel do forno", Backup::Restore::Openings.say("extension:forno_painel" => nil).sole, "by its own name with its code not loaded"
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
      perform_enqueued_jobs(only: Extension::NativesJob) while enqueued_jobs.any? { it["job_class"] == "Extension::NativesJob" }
    end

    def follow(left, back: false)
      switched_from(left, back:).then { |state| Backup::Restore::Closing.settle(state); Backup::Restore::Beside.follow(state) }
    end

    def with_the_files_as_they_are
      files = Dir[File.join(Harness::RulesFile.folder(@harness_machine.home), "*")].to_h { [ it, File.binread(it) ] }
      yield.tap { files.each { |path, content| File.binwrite(path, content) } }
    end

    def grant(tool)
      run = Run.create!(kind: "question_resume", status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "harness" => @harness.id, "question" => "ASK-1" })
      Question.record_denials([ Harness::AllowRule::Denial.new(tool:, detail: nil) ], run:).sole.tap { |question| in_person { question.respond(answer: "liberar sempre") } }
    end
end
