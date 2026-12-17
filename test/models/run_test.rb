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

  test "requeues the waiting runs when Solid Queue starts" do
    assert_enqueued_with job: Run::ExecutionJob, args: [ runs(:queued_demo) ] do
      SolidQueue::Supervisor.lifecycle_hooks[:start].each { it.call(nil) }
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
    def start(kind, arguments: {})
      acting_as(:owner) { Run.start(kind, arguments:) }
    end

    # A run of the kind stopped on its first step's error, as the owner started it.
    def failed(kind)
      start(kind, arguments: { fail: "one", fail_attempts: 9 }).tap(&:execute_now).reload.tap { assert it.failed? }
    end
end
