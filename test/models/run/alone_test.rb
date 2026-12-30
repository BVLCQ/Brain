require "test_helper"

# Tentar de novo and Continuar take a run up again as a new one starts (#382): never beside another at work that it may not
# work with, and in the same words. One matrix over every kind the app defines, each with the runs that keep it out.
class Run::AloneTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, BackupWorkspace

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  # The only one whose runs go side by side: the styleguide's, which touches nothing.
  SIDE_BY_SIDE = %w[ demo ].freeze

  setup do
    @harness = harnesses(:claude_code)
    @memory = Memory::Runtime::Kinds.names + Memory::Runtime::Kinds.decider_names
  end

  test "every kind that is not said to go side by side says what it may not work beside" do
    assert_equal SIDE_BY_SIDE, app_kinds.reject(&:alone).map(&:name)
    assert_equal app_kinds.map(&:name).sort, [ *SIDE_BY_SIDE, *cases.keys ].sort
  end

  test "waits, taken up again or new, while one it may not work beside is at work, and goes ahead once it ends" do
    cases.each do |kind, (words, others)|
      others.each do |other|
        { "Tentar de novo" => :failed, "Continuar" => :running }.each do |control, status|
          name = "#{control} #{kind} beside #{other}"
          old = left_behind(kind, status)
          at_work = acting_as(:owner) { Run.start(other, arguments: arguments_of(other)) }
          take_up = -> { acting_as(:owner) { status == :failed ? old.retry : old.resume } }

          refused(words, "#{name}, in the queue") { take_up.call }
          refused(words, "a new #{kind} beside #{other}") { acting_as(:owner) { Run.start(kind, arguments: arguments_of(kind)) } }
          Run::Lock.hold(at_work) do
            at_work.update!(status: Run::STATUSES[:running])
            refused(words, "#{name}, running") { take_up.call }
            acting_as(:owner) { at_work.cancel }
            refused(@memory.include?(kind) ? ending : words, "#{name}, canceled with its step at work") { take_up.call }
          end
          assert_equal [ Run::STATUSES[status], 1, [] ], [ old.reload.status, old.attempts, old.events.where(action: %w[ run_retried run_resumed ]).to_a ], name

          assert take_up.call, "#{name}, once it ended"
          assert old.reload.queued?, name
          put_away
        end
      end
    end
  end

  test "is kept out by neither an old one nobody runs, nor itself" do
    old, interrupted = left_behind("backup", :failed), left_behind("backup", :running)
    Run::Lock.hold(old) { assert acting_as(:owner) { old.retry }, "its own job lets go of it in a moment" }
    assert old.reload.queued?
    refused(I18n.t("backups.refusals.running"), "the other one now") { acting_as(:owner) { interrupted.resume } }
  end

  test "keeps apart only what would meet: another agent's home and another session go ahead" do
    codex = acting_as(:owner) { Harness.of("codex").tap(&:save!) }
    acting_as(:owner) do
      Run.start(:harness_connect, arguments: { harness: codex.id })
      Run.start(:question_resume, arguments: { question: "ASK-0905", harness: codex.id, session: "outra-sessao" })
      assert left_behind("harness_test", :failed).retry
      assert left_behind("question_resume", :failed).retry
    end
  end

  test "a job that may go side by side is tried again beside another of its kind" do
    old = left_behind("demo", :failed)
    acting_as(:owner) { Run.start(:demo) }
    assert acting_as(:owner) { old.retry }
    assert_equal 2, Run.where(kind: "demo", status: "na-fila").where(id: old.id..).count
  end

  test "a copy tried again waits for a restore, as a new one does" do
    old = left_behind("backup", :failed)
    while_restoring { refused(I18n.t("backups.refusals.restoring"), "Tentar de novo") { acting_as(:owner) { old.retry } } }
    assert acting_as(:owner) { old.retry }
  end

  # Beside a copy, an Auto-sync, the memory's work or an agent being connected it goes: Export::Drive.busy says why.
  test "a send to Drive waits for a restore and for an update, new or taken up again, and for nothing else" do
    old = left_behind("export_send", :failed)
    job = Struct.new(:running?, :read)
    { Backup::Restore => [ job.new(false, { "status" => "succeeded" }), :drive_restoring ], Update => [ job.new(true), :drive_updating ] }.each do |owner, (at_it, words)|
      standing_in(owner, :job, at_it) do
        refused(I18n.t(words, scope: "exports.refusals"), "Tentar de novo") { acting_as(:owner) { old.retry } }
        refused(I18n.t(words, scope: "exports.refusals"), "a new one") { acting_as(:owner) { Run.start(:export_send) } }
      end
    end

    acting_as(:owner) { %w[ backup auto_sync memory_sync harness_connect question_resume ].each { Run.start(it, arguments: arguments_of(it)) } }
    assert acting_as(:owner) { old.retry }
  end

  test "who may not take it up is told so, never what else is at work" do
    old = left_behind("harness_connect", :failed)
    acting_as(:owner) { Run.start(:harness_test, arguments: arguments_of("harness_test")) }
    %i[ agent relay unattended ].each do |who|
      assert_raises(Brain::Error::GateRequired, Brain::Error::ForbiddenPresence) { acting_as(who) { old.retry } }
    end
  end

  private
    # Each kind's words, and a kind at work that keeps it out: another of its own, and one it shares the ground with.
    def cases
      {
        "auto_sync" => [ I18n.t("auto_sync.refusals.running"), %w[ auto_sync ] ],
        "inbox_dump" => [ I18n.t("inbox_dump.refusals.running"), %w[ inbox_dump ] ],
        "backup" => [ I18n.t("backups.refusals.running"), %w[ backup ] ],
        "brain2_import" => [ I18n.t("imports.refusals.running"), %w[ brain2_import ] ],
        "brain2_switch" => [ I18n.t("imports.refusals.switching"), %w[ brain2_switch brain2_return ] ],
        "brain2_return" => [ I18n.t("imports.refusals.switching"), %w[ brain2_return brain2_switch ] ],
        "export_send" => [ I18n.t("exports.refusals.drive_at_work"), %w[ export_send ] ],
        "calendar_send" => [ I18n.t("doors.calendar.sending.at_work"), %w[ calendar_send ] ],
        "folder_send" => [ I18n.t("doors.folder.sending.at_work"), %w[ folder_send page_send copy_send ] ],
        "page_send" => [ I18n.t("doors.folder.sending.at_work"), %w[ page_send folder_send copy_send ] ],
        "copy_send" => [ I18n.t("doors.folder.sending.at_work"), %w[ copy_send folder_send page_send ] ],
        "connection_probe" => [ I18n.t("configurations.connection_probes.create.already_running"), %w[ connection_probe ] ],
        "setup_draft" => [ I18n.t("setup.drafts.refusals.running"), %w[ setup_draft ] ],
        "setup_machine_check" => [ I18n.t("setup.machine_checks.create.running"), %w[ setup_machine_check ] ],
        "harness_connect" => [ I18n.t("harnesses.refusals.running", agent: @harness.name), %w[ harness_connect harness_test ] ],
        "harness_test" => [ I18n.t("harnesses.refusals.running", agent: @harness.name), %w[ harness_test harness_connect ] ],
        "question_resume" => [ I18n.t("questions.refusals.resuming"), %w[ question_resume ] ],
        **@memory.index_with { |kind| [ I18n.t("configurations.memory_setup_jobs.busy"), [ kind, kind == "decider_stop" ? "memory_sync" : "decider_stop" ] ] }
      }
    end

    def ending = I18n.t("configurations.memory_setup_jobs.ending")

    def app_kinds = Run.kinds.values.reject { it.name.start_with?("test_") }

    def arguments_of(kind)
      case kind
      when "harness_connect", "harness_test" then { harness: @harness.id }
      when "question_resume" then { question: "ASK-0904", harness: @harness.id, session: SESSION }
      else {}
      end
    end

    # A run of the kind that stopped on an error, or that a crash left in the middle of its first step.
    def left_behind(kind, status)
      acting_as(:owner) { Run.start(kind, arguments: arguments_of(kind)) }.tap do |run|
        run.steps.first.update!(state: status == :failed ? "falhou" : "rodando")
        run.update!(status: Run::STATUSES[status])
      end
    end

    def refused(words, name, &)
      assert_equal words, assert_raises(Brain::Error::Validation, name, &).message, name
    end

    def put_away
      Run.where(status: %w[ na-fila rodando ]).update_all(status: Run::STATUSES[:succeeded])
    end

    def while_restoring(&) = standing_in(Backup::Restore, :under_way?, true, &)

    def standing_in(owner, method, answer)
      original = owner.method(method)
      owner.define_singleton_method(method) { answer }
      yield
    ensure
      owner.define_singleton_method(method, original)
    end
end
