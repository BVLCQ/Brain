require "test_helper"

# Live jobs (E-12, U3, P3-06): a run's steps resolve in order, each journaled before its work starts and after it ends;
# a failed step is tried again without running the steps done; an interrupted run is taken up again only where that is
# safe; and who may start, retry, resume and cancel a run is the class of the command that starts it (ADR-0003).
class RunTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup { RunKinds::CALLS.clear }

  test "starts a run with its steps to do, keeps who started it, and enqueues its job once committed" do
    run = acting_as(:relay) { Run.start(:demo, prov: "declarado") }

    assert run.queued?
    assert_equal %w[ request source record ], run.steps.map(&:key)
    assert_equal [ "Ler o pedido", "Consultar a fonte de demonstração", "Registrar o resultado" ], run.steps.map(&:label)
    assert run.steps.all?(&:pending?)
    assert_equal [ "agent", "agent", "claude-code", "pode registrar" ], [ run.presence, run.actor_kind, run.actor_name, run.quote ]
    assert_enqueued_with job: Run::ExecutionJob, args: [ run ]
    assert_equal [ [ "run_launched", "agent", { "kind" => "demo" } ] ], run.events.pluck(:action, :presence, :particulars)
  end

  test "runs the steps in order until one fails, with the failure's message on its step" do
    run = start(:demo)
    perform_enqueued_jobs

    run.reload
    assert run.failed?
    assert_equal %w[ feito falhou a-fazer ], run.steps.map(&:state)
    assert_equal "A fonte de demonstração não respondeu.", run.steps.second.message
    assert_equal %w[ run_launched run_step_started run_step_done run_step_started run_failed ], run.events.order(:id).pluck(:action)
  end

  test "tries the failed step again and finishes, never running a step that was done" do
    run = start(:test_fact, arguments: { fail: "two" })
    run.execute_now
    assert_equal 1, RunKinds.calls(run, "one")

    clear_enqueued_jobs
    assert_enqueued_jobs(1, only: Run::ExecutionJob) { assert acting_as(:owner) { run.retry } }
    perform_enqueued_jobs

    run.reload
    assert run.succeeded?
    assert run.finished_at
    assert_equal 2, run.attempts
    assert_equal %w[ feito feito feito ], run.steps.map(&:state)
    assert_nil run.steps.second.message
    assert_equal({ "one" => 1, "two" => 2, "three" => 1 }, %w[ one two three ].index_with { RunKinds.calls(run, it) })
  end

  test "a second retry finds nothing to retry and changes nothing" do
    run = runs(:failed_demo)

    assert acting_as(:owner) { run.retry }
    assert_no_difference -> { Event.count } do
      assert_not acting_as(:owner) { run.retry }
    end
    assert_enqueued_jobs 1, only: Run::ExecutionJob
    assert_equal 2, run.reload.attempts
  end

  test "journals a step as running, committed, before its work starts" do
    run = start(:test_fact)
    seen = nil
    work = Run.kinds["test_fact"]["two"].work
    Run.kinds["test_fact"].steps[1] = Run.kinds["test_fact"].steps[1].with(work: ->(r) {
      seen = [ Run::Step.find_by(run: r, key: "two").state, Event.where(eventable: r, action: "run_step_started").count ]
    })

    run.execute_now

    assert_equal [ "rodando", 2 ], seen
  ensure
    Run.kinds["test_fact"].steps[1] = Run.kinds["test_fact"].steps[1].with(work:) if work
  end

  test "speaks with its starter's voice in the steps, and journals them as the system" do
    run = acting_as(:agent) { Run.start(:test_fact, prov: "observado") }
    run.execute_now

    assert_equal %w[ agent agent agent ], RunKinds.voices(run)
    assert_equal [ "agent" ], run.events.where(action: "run_launched").pluck(:presence)
    assert_equal [ "system" ], run.events.where.not(action: "run_launched").distinct.pluck(:presence)
    assert_equal [ "sistema" ], run.events.where.not(action: "run_launched").distinct.pluck(:prov)
  end

  test "takes up an interrupted run at its step when the kind says the step may run again" do
    run = start(:test_fact, arguments: { crash: "two" })
    assert_raises(RunKinds::Crash) { run.execute_now }

    run.reload
    assert run.running?
    assert run.interrupted?
    assert_equal "interrompido", run.state
    assert_equal %w[ feito rodando a-fazer ], run.steps.map(&:state)

    assert acting_as(:owner) { run.resume }
    perform_enqueued_jobs

    assert run.reload.succeeded?
    assert_equal({ "one" => 1, "two" => 2, "three" => 1 }, %w[ one two three ].index_with { RunKinds.calls(run, it) })
  end

  test "stops an interrupted step that may not run again as failed, for the owner to decide" do
    run = start(:test_once, arguments: { crash: "two" })
    assert_raises(RunKinds::Crash) { run.execute_now }

    assert acting_as(:owner) { run.resume }
    perform_enqueued_jobs

    run.reload
    assert run.failed?
    assert_equal %w[ feito falhou a-fazer ], run.steps.map(&:state)
    assert_equal "O Brain parou no meio deste passo. Confira o que ele já fez e tente de novo.", run.steps.second.message
    assert_equal 1, RunKinds.calls(run, "two")

    acting_as(:owner) { run.retry }
    perform_enqueued_jobs
    assert run.reload.succeeded?
    assert_equal 2, RunKinds.calls(run, "two")
  end

  test "ends as not done a door's press that waited past its hour, and goes out when he presses again" do
    run = start(:test_door)

    travel Run::PRESS_LASTS + 1.minute do
      run.reload.execute_now

      assert run.reload.failed?
      assert_empty RunKinds.voices(run)
      assert_equal "Este pedido esperou mais de uma hora para começar, por exemplo com o Brain desligado ou o computador dormindo, e nada foi enviado. " \
        "Se ainda quiser, tente de novo.", run.steps.first.message
      assert_equal({ "kind" => "test_door", "step" => "one", "attempt" => 1, "waited" => true }, run.events.order(:id).last.particulars)

      acting_as(:owner) { assert run.retry }
      run.reload.execute_now
      assert run.reload.succeeded?
    end
  end

  test "takes up a door's press within its hour, and any other kind's however long it waited" do
    door, fact = start(:test_door), start(:test_fact)

    travel(Run::PRESS_LASTS - 1.minute) { door.reload.execute_now }
    travel(3.days) { fact.reload.execute_now }

    assert door.reload.succeeded?
    assert fact.reload.succeeded?
  end

  test "never says that nothing was sent of a door's run cut halfway, or of one pressed again" do
    cut = start(:test_door, arguments: { crash: "one" })
    assert_raises(RunKinds::Crash) { cut.execute_now }
    between = start(:test_door)
    between.steps.first.finish
    again = failed(:test_door)
    acting_as(:owner) { again.retry }

    travel 2.days do
      [ cut, between, again ].each do |run|
        assert_no_difference(-> { RunKinds.calls(run) }) { run.reload.execute_now }
        assert run.reload.failed?
        assert_match(/ficou mais de uma hora parado.*Confira o que ele já fez/, run.steps.find(&:failed?).message)
      end
    end
  end

  test "leaves alone a run another process holds, and one that is not running" do
    run = runs(:interrupted_demo)

    Run::Lock.hold(run) do
      assert_not run.interrupted?
      assert_equal "rodando", run.state
      assert_not acting_as(:owner) { run.resume }
    end
    assert run.interrupted?

    [ runs(:failed_demo), runs(:queued_demo), runs(:succeeded_demo) ].each do |other|
      assert_not acting_as(:owner) { other.resume }, other.status
    end
    assert_no_enqueued_jobs only: Run::ExecutionJob
  end

  # The page reads the row, the job ends the run and lets its lock go, and only then does the page ask for the lock.
  test "never says interrupted of a run that ended after it was read" do
    { "concluido" => :test_fact, "falhou" => :demo }.each do |status, kind|
      run = start(kind)
      run.update_column(:status, "rodando")
      read = Run.find(run.id)
      Run.find(run.id).execute_now

      assert_equal [ status, "rodando" ], [ Run.find(run.id).status, read.status ]
      assert_not read.interrupted?
      assert_equal "rodando", read.state
    end
    assert runs(:interrupted_demo).interrupted?, "one that nobody ended is interrupted all the same"
  end

  # The job's write comes from another process, so it clears nothing of the page's query cache: written here by the connection itself.
  test "asks past the request's query cache whether a run still runs" do
    run = runs(:interrupted_demo)

    Run.cache do
      assert run.interrupted?
      assert Run.exists?(id: run.id, status: "rodando")
      Run.connection.raw_connection.execute("UPDATE runs SET status = 'concluido' WHERE id = #{run.id}")
      assert Run.exists?(id: run.id, status: "rodando"), "the cache still says it runs"
      assert_not run.interrupted?
    end
  end

  test "takes up a run a crash stopped between two steps at the next step to do" do
    run = runs(:between_steps_demo)
    assert run.interrupted?

    assert acting_as(:owner) { run.resume }
    assert_equal "source", run.events.find_by(action: "run_resumed").particulars["step"]
    perform_enqueued_jobs

    run.reload
    assert_equal %w[ feito falhou a-fazer ], run.steps.map(&:state)
    assert_equal "A fonte de demonstração não respondeu.", run.steps.second.message
  end

  test "enqueues again the job of every run still waiting in the queue, and of no other" do
    assert_enqueued_jobs 1, only: Run::ExecutionJob do
      Run.requeue_waiting
    end
    assert_enqueued_with job: Run::ExecutionJob, args: [ runs(:queued_demo) ]
  end

  # A worker starts when Solid Queue does, and again when the supervisor replaces one that died: the jobs that worker had
  # claimed are failed, never run again, so a run whose job died before its first step began would wait forever.
  test "requeues the waiting runs whenever a Solid Queue worker starts" do
    assert_enqueued_with job: Run::ExecutionJob, args: [ runs(:queued_demo) ] do
      SolidQueue::Worker.lifecycle_hooks[:start].each { it.call(nil) }
    end
  end

  test "runs a waiting run once though its job was enqueued twice" do
    run = start(:test_fact)
    Run.requeue_waiting
    perform_enqueued_jobs

    assert run.reload.succeeded?
    assert_equal 3, RunKinds.calls(run)
  end

  test "keeps an installed Brain's run locks in its data folder, never in the release" do
    Dir.mktmpdir do |data|
      previous, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], data
      run = runs(:interrupted_demo)

      Run::Lock.hold(run) { assert_not run.interrupted? }
      assert_equal 1, Dir.glob(File.join(data, "tmp/runs/*-9103.lock")).size
    ensure
      ENV["BRAIN_DATA_DIR"] = previous
    end
  end

  test "removes a run's lock once its job ends it, and keeps a failed run's for its retry" do
    with_data_folder do |locks|
      succeeded = start(:test_fact).tap(&:execute_now)
      canceled = start(:test_fact, arguments: { cancel: "one" }).tap(&:execute_now)
      failed = start(:test_fact, arguments: { fail: "two" }).tap(&:execute_now)

      assert succeeded.reload.succeeded?
      assert canceled.reload.canceled?
      assert failed.reload.failed?
      assert_equal [ lock_name(failed) ], locks.call
    end
  end

  test "removes a canceled run's lock once the cancel commits, unless its job still holds it" do
    with_data_folder do |locks|
      failed, held = runs(:failed_demo), runs(:interrupted_demo)
      [ failed, held ].each { Run::Lock.hold(it) { } }

      acting_as(:owner) { failed.cancel }
      Run::Lock.hold(held) do
        acting_as(:owner) { held.cancel }
        assert_equal [ lock_name(held) ], locks.call
      end
    end
  end

  test "never removes a lock another process holds" do
    with_data_folder do |locks|
      run = runs(:succeeded_demo)

      Run::Lock.hold(run) do
        assert_not Run::Lock.remove(run)
        Run.remove_finished_locks
        assert_equal [ lock_name(run) ], locks.call
      end

      assert Run::Lock.remove(run)
      assert_empty locks.call
      assert_not Run::Lock.remove(run)
    end
  end

  test "sweeps the locks of finished runs when a Solid Queue worker starts, and no other" do
    with_data_folder do |locks|
      finished = [ runs(:succeeded_demo), runs(:canceled_demo) ]
      kept = [ runs(:failed_demo), runs(:queued_demo), runs(:interrupted_demo) ]
      (finished + kept).each { Run::Lock.hold(it) { } }
      other_database = File.join(ENV["BRAIN_DATA_DIR"], "tmp/runs/other.sqlite3-#{runs(:succeeded_demo).id}.lock")
      FileUtils.touch(other_database)

      SolidQueue::Worker.lifecycle_hooks[:start].each { it.call(nil) }

      assert_equal kept.map { lock_name(it) }.sort, locks.call
      assert File.exist?(other_database)
    end
  end

  test "sweeps the working folders of runs nobody runs, keeping one it cannot blame on a run" do
    with_data_folder do
      finished = work_folder_of(runs(:succeeded_demo))
      crashed = work_folder_of(runs(:between_steps_demo))
      unmarked = @harness_machine.work_dir

      Run.remove_finished_work_dirs

      assert_not File.exist?(finished), "the folder of a run that ended goes"
      assert_not File.exist?(crashed), "the folder of a run no process holds goes too"
      assert File.directory?(unmarked), "a folder with no run's mark stays"
    end
  end

  test "keeps the working folder of a run a process holds a lock for" do
    with_data_folder do
      held = work_folder_of(runs(:queued_demo))

      Run::Lock.hold(runs(:queued_demo)) { Run.remove_finished_work_dirs }

      assert File.directory?(held), "an active run's folder stays"
    end
  end

  test "sweeps nothing, and raises nothing, when the agents-work folder cannot be read" do
    original = Dir.method(:children)
    finished = work_folder_of(runs(:succeeded_demo))
    folder = File.join(@harness_machine.work_root.to_s, "agents-work")
    Dir.singleton_class.define_method(:children) do |path|
      path.to_s == folder ? raise(Errno::EACCES) : original.call(path)
    end

    Run.remove_finished_work_dirs

    assert File.directory?(finished), "what it cannot list it never deletes, and a boot is never aborted"
  ensure
    Dir.singleton_class.define_method(:children, original)
  end

  test "a second job of a run finds nothing left to do" do
    run = start(:test_fact)
    run.execute_now
    run.execute_now

    assert run.reload.succeeded?
    assert_equal 3, RunKinds.calls(run)
  end

  test "cancels before the next step, letting the running step finish" do
    run = start(:test_fact, arguments: { cancel: "one" })
    run.execute_now

    run.reload
    assert run.canceled?
    assert run.finished_at
    assert_equal %w[ feito a-fazer a-fazer ], run.steps.map(&:state)
    assert_equal 1, RunKinds.calls(run)
    assert_not run.events.exists?(action: "run_succeeded")
  end

  test "records a step that fails after a cancel as canceled, never as a run that stopped on an error" do
    run = start(:test_fact, arguments: { cancel: "two", fail: "two" })
    run.execute_now

    run.reload
    assert run.canceled?
    assert_equal %w[ feito falhou a-fazer ], run.steps.map(&:state)
    assert_equal %w[ run_launched run_step_started run_step_done run_step_started run_canceled run_failed ], run.events.order(:id).pluck(:action)
    assert_equal({ "kind" => "test_fact", "step" => "two", "attempt" => 1, "canceled" => true }, run.events.find_by(action: "run_failed").particulars)
    assert_not run.events.find_by(action: "run_canceled").particulars.key?("canceled")
  end

  test "keeps a plain failure unmarked" do
    run = start(:test_fact, arguments: { fail: "two" })
    run.execute_now

    assert run.reload.failed?
    assert_not run.events.find_by(action: "run_failed").particulars.key?("canceled")
  end

  test "cancels a failed or queued run, and leaves an ended one alone" do
    assert acting_as(:owner) { runs(:failed_demo).cancel }
    assert acting_as(:owner) { runs(:queued_demo).cancel }
    assert runs(:queued_demo).reload.canceled?

    assert_no_difference -> { Event.count } do
      assert_not acting_as(:owner) { runs(:succeeded_demo).cancel }
      assert_not acting_as(:owner) { runs(:canceled_demo).cancel }
    end
  end

  test "puts an interrupted run's step back to do when it cancels, and leaves a step a process runs alone" do
    run = runs(:interrupted_demo)
    Run::Lock.hold(run) do
      acting_as(:owner) { run.cancel }
      assert_equal %w[ feito rodando a-fazer ], run.reload.steps.map(&:state)
    end

    other = runs(:interrupted_fact)
    acting_as(:agent) { other.cancel(prov: "observado") }
    assert other.reload.canceled?
    assert_equal %w[ feito a-fazer a-fazer ], other.steps.map(&:state)
  end

  test "undoing a start cancels the run" do
    run = start(:demo)

    acting_as(:owner) { run.events.find_by(action: "run_launched").undo }

    assert run.reload.canceled?
    assert_equal run.events.find_by(action: "run_launched"), run.events.find_by(action: "run_canceled").undoes_event
  end

  # Desfazer takes a job out of the queue; one that began, ended or was canceled is past it, and it says so.
  test "refuses to undo a start once the run left the queue, and says where it stops" do
    { began: ->(run) { run.execute_now }, canceled: ->(run) { run.cancel } }.each do |name, past|
      run = start(:demo)
      launched = run.events.find_by(action: "run_launched")
      assert_equal :undoable, launched.undo_state, name
      acting_as(:owner) { past.(run) }

      assert_nil launched.undo_state, name
      count = Event.count
      refusal = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { launched.undo } }
      assert_equal count, Event.count
      assert_equal :run_started, refusal.key, name
      assert_match(/\Arun_launched: o trabalho já saiu da fila .* runs\.cancel/, refusal.message, name)
    end
  end

  test "words an unexpected error for the owner and reports it, never showing its own message" do
    run = start(:test_fact, arguments: { error: "two" })

    assert_error_reported(ArgumentError) { run.execute_now }

    step = run.reload.steps.second
    assert step.failed?
    assert_equal "Este passo deu um erro inesperado. Tente de novo.", step.message
    assert_not_includes step.message, "interno"
  end

  test "keeps a failure's message as text, at most a few lines" do
    run = start(:test_fact, arguments: { fail: "one", message: "<script>alert(1)</script> A fonte caiu. " + "x" * 900 })
    run.execute_now

    message = run.reload.steps.first.message
    assert message.start_with?("<script>alert(1)</script> A fonte caiu.")
    assert_equal Run::Step::MESSAGE_LIMIT, message.size
  end

  test "refuses a kind it does not know, and one declared without steps or with a class ADR-0003 does not have" do
    assert_raises(ArgumentError) { acting_as(:owner) { Run.start(:forno) } }
    assert_raises(ArgumentError) { Run.define(:vazio, as: :fact) { } }
    assert_raises(ArgumentError) { Run.define(:estranho, as: :read) { step(:one) { } } }
    assert_raises(ArgumentError) { Run.define(:duplo, as: :fact) { step(:one) { }; step(:one) { } } }
    assert_nil Run.kinds["vazio"]
  end

  # A kind declared in person (Conectar, which issues a token): an agent relaying the owner may not start, retry or resume
  # it, since its steps run in the voice that started it; cancelling stops it, which the class lets him do.
  test "keeps a kind declared in person the owner's own session's, cancel aside" do
    %i[ relay agent unattended system ].each do |who|
      assert_raises(Brain::Error, who.to_s) { acting_as(who) { Run.start(:test_in_person, prov: "observado") } }
    end

    to_retry = start(:test_in_person, arguments: { fail: "one" }).tap(&:execute_now)
    interrupted = start(:test_in_person, arguments: { crash: "two" })
    assert_raises(RunKinds::Crash) { interrupted.execute_now }

    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { to_retry.reload.retry } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:relay) { interrupted.reload.resume } }
    assert acting_as(:owner) { to_retry.reload.retry }
    assert acting_as(:relay) { interrupted.reload.cancel }
  end

  # An isolated routine (G-05, Auto-sync's shape): a failed step is recorded and the run goes on to the next, and the run
  # ends concluído once its last step ran; a retry runs every step that is not done again, never one that is.
  test "goes on past a failed step in an isolated run, records each failure, and ends concluído once the last step ran" do
    run = start(:test_isolated, arguments: { fail: "two" })
    run.execute_now

    run.reload
    assert run.succeeded?
    assert_equal %w[ feito falhou feito ], run.steps.map(&:state)
    assert_equal "A fonte de teste não respondeu.", run.steps.second.message
    assert_equal %w[ run_launched run_step_started run_step_done run_step_started run_step_failed run_step_started run_succeeded ],
      run.events.order(:id).pluck(:action)
    assert_equal({ "kind" => "test_isolated", "step" => "two", "attempt" => 1 }, run.events.find_by(action: "run_step_failed").particulars)
    assert_equal [ "system" ], run.events.where(action: "run_step_failed").pluck(:presence)

    clear_enqueued_jobs
    assert_enqueued_jobs(1, only: Run::ExecutionJob) { assert acting_as(:owner) { run.retry } }
    perform_enqueued_jobs

    run.reload
    assert run.succeeded?
    assert_equal 2, run.attempts
    assert_equal %w[ feito feito feito ], run.steps.map(&:state)
    assert_equal({ "one" => 1, "two" => 2, "three" => 1 }, %w[ one two three ].index_with { RunKinds.calls(run, it) })
    assert_not acting_as(:owner) { run.reload.retry }, "nothing left to try again"
    assert_equal 2, run.attempts
  end

  test "ends steps that had nothing to do as skipped, with their reason, and ones with a warning or a question as the owner reads them" do
    run = start(:test_isolated, arguments: { skip: "one", ask: "two", result: "three" })
    run.execute_now

    run.reload
    assert run.succeeded?
    assert_equal %w[ pulado pergunta feito ], run.steps.map(&:state)
    assert_equal [ "Nada a fazer aqui.", "Uma pergunta para você.", "Feito: three" ], run.steps.map(&:message)
    assert_equal %w[ run_launched run_step_started run_step_done run_step_started run_step_done run_step_started run_succeeded ],
      run.events.order(:id).pluck(:action), "nothing failed"

    warned = start(:test_isolated, arguments: { warn: "two" }).tap(&:execute_now)
    assert_equal %w[ feito aviso feito ], warned.reload.steps.map(&:state)
    assert_equal "Sem agente.", warned.steps.second.message
    assert warned.succeeded?
  end

  test "speaks as the system in an isolated run's steps whatever voice started it, and keeps the starter on the run" do
    run = acting_as(:relay) { Run.start(:test_isolated, prov: "declarado") }
    run.execute_now

    assert_equal %w[ system system system ], RunKinds.voices(run)
    assert_equal [ "agent", "agent", "claude-code", "pode registrar" ], [ run.reload.presence, run.actor_kind, run.actor_name, run.quote ]
    assert_equal [ "agent" ], run.events.where(action: "run_launched").pluck(:presence)
    assert_equal %w[ Core Core git_repos ], run.steps.map { |step| run.definition.owner_of(step.key) || "Core" }
  end

  test "fails an interrupted step that may not run again and goes on with the rest, in an isolated run" do
    run = start(:test_isolated, arguments: { crash: "two" })
    assert_raises(RunKinds::Crash) { run.execute_now }

    assert run.reload.interrupted?
    assert acting_as(:owner) { run.resume }
    perform_enqueued_jobs

    run.reload
    assert run.succeeded?, "the interrupted step stopped as failed and the routine went on"
    assert_equal %w[ feito falhou feito ], run.steps.map(&:state)
    assert_equal I18n.t("runs.failures.interrupted"), run.steps.second.message
    assert_equal({ "kind" => "test_isolated", "step" => "two", "attempt" => 1, "interrupted" => true },
      run.events.find_by(action: "run_step_failed").particulars)
    assert_equal({ "one" => 1, "two" => 1, "three" => 1 }, %w[ one two three ].index_with { RunKinds.calls(run, it) })
  end

  test "refuses a kind whose steps would speak with a voice Run does not know, and a step declared twice" do
    error = assert_raises(ArgumentError) { Run.define :test_voice, as: :fact, voice: :owner do
      step(:one) { |run| run }
    end }
    assert_match "voice", error.message
    assert_raises(ArgumentError) { Run.define :test_twice, as: :fact do
      step(:one) { |run| run }
      step(:one) { |run| run }
    end }
  end

  # Who may start, retry, resume and cancel follows the class of the command that starts the run (ADR-0003): the
  # demo is an owner act, the test kinds a fact and a door.
  PRESENCE_ROWS = {
    demo: { owner: nil, relay: nil, agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence, system: nil },
    test_fact: { owner: nil, relay: nil, agent: nil, unattended: nil, system: nil },
    test_door: { owner: nil, relay: nil, agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence,
      system: Brain::Error::ForbiddenPresence }
  }.freeze

  PRESENCE_ROWS.each do |kind, row|
    row.each do |who, refusal|
      test "#{refusal ? "refuses" : "lets"} #{who} start, retry, resume and cancel a #{kind} run" do
        prov = { prov: "observado" }
        started = start(kind, arguments: { fail: "one", crash: "one" })
        assert_raises(RunKinds::Crash) { started.execute_now } unless kind == :demo

        to_retry, to_cancel = failed(kind), failed(kind)
        acts = {
          start: -> { Run.start(kind, **prov) },
          resume: -> { started.reload.resume(**prov) },
          retry: -> { to_retry.retry(**prov) },
          cancel: -> { to_cancel.cancel(**prov) }
        }

        acts.each do |act, call|
          if refusal
            assert_no_difference -> { Event.count } do
              assert_raises(refusal, "#{who} #{act}") { acting_as(who) { call.() } }
            end
          else
            acting_as(who) { call.() }
          end
        end
      end
    end
  end

  private
    # Run locks in a folder of their own; the block gets what this database's locks are, by file name.
    def with_data_folder
      Dir.mktmpdir do |data|
        previous, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], data
        database = File.basename(ActiveRecord::Base.connection_db_config.database.to_s)
        yield -> { Dir.children(File.join(data, "tmp/runs")).select { it.start_with?("#{database}-") }.sort }
      ensure
        ENV["BRAIN_DATA_DIR"] = previous
      end
    end

    def lock_name(run)
      "#{File.basename(ActiveRecord::Base.connection_db_config.database.to_s)}-#{run.id}.lock"
    end

    # A working folder with the run's mark in it, as a session leaves one behind (Harness::Session).
    def work_folder_of(run)
      @harness_machine.work_dir.tap { File.write(File.join(it.to_s, Harness::Session::RUN_FILE), "#{run.id}\n") }
    end

    def start(kind, arguments: {})
      acting_as(:owner) { Run.start(kind, arguments:) }
    end

    # A run of the kind stopped on its first step's error, as the owner started it.
    def failed(kind)
      start(kind, arguments: { fail: "one", fail_attempts: 9 }).tap(&:execute_now).reload.tap { assert it.failed? }
    end
end
