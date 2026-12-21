# A live job (E-12, U3, spec/04 §6): a run of a kind of job (Run::Kind), its steps resolving one by one to ✓, or to an
# error the owner can act on. It never locks the screen: the run is a record, so the owner leaves while it runs, and
# its page shows where it is whenever he comes back.
#
# Who may start a run, retry it, resume it and cancel it is the autonomy policy's row for the class of the command that
# starts it (`Run.define … as:`, ADR-0003), judged for whoever speaks now. The run keeps that voice, and the job speaks
# with it while it runs the steps, so a step's own writes answer to the same policy. The steps' journal is the system's.
#
# Crash safety (pitfalls 12–15):
# - a step is journaled as running, committed, before its work starts, and as done after it ends;
# - a done step never runs again: a retry or a resume takes the run up at its first unfinished step;
# - liveness is a lock (Run::Lock): a run that says it is running and whose lock nobody holds was interrupted (a crash,
#   a restart), and a resume runs its interrupted step again only when the kind declared it idempotent; otherwise the
#   step stops as failed, and the owner decides.
class Run < ApplicationRecord
  include Eventable

  # The statuses are data, in PT-BR (STYLE.md); the code reads them by name. `interrompido` is no status: it is what a
  # running run whose lock nobody holds is (state).
  STATUSES = { queued: "na-fila", running: "rodando", failed: "falhou", succeeded: "concluido", canceled: "cancelado" }.freeze
  INTERRUPTED = "interrompido"

  # The step's work raises this with a PT-BR message the owner can act on.
  class Failure < StandardError; end

  has_many :steps, -> { order(:position) }, class_name: "Run::Step", inverse_of: :run

  # The run's own verbs are facts (ADR-0003): whether its starter may start, retry, resume or cancel it is judged first,
  # by its kind's class (authorize_for). Undoing a start cancels the run.
  acts :launched, as: :fact, undo: ->(_event, **provenance) { cancel(**provenance) }
  acts :retried, :resumed, :canceled, :step_started, :step_done, :failed, :succeeded, as: :fact

  validates :status, inclusion: { in: STATUSES.values }
  validates :presence, inclusion: { in: Current::PRESENCES }
  validates :kind, inclusion: { in: ->(_) { Run.kinds.keys } }, on: :create

  STATUSES.each { |name, status| define_method(:"#{name}?") { self.status == status } }

  after_commit :enqueue_execution, if: -> { @execute_after_commit }
  after_commit :broadcast_progress
  after_commit :remove_lock, if: :finished?

  class << self
    def kinds
      @kinds ||= {}
    end

    # Enqueues the job of every run still waiting in the queue. A run's job is enqueued after its commit, in the queue's
    # own database, so a crash between the two leaves a queued run that no job will take; every Solid Queue worker calls
    # this when it starts (config/initializers/runs.rb). A run whose job is still there gets a second one, which waits
    # for the first to let go of the run's lock and then finds nothing left to do (execute_now).
    def requeue_waiting
      where(status: STATUSES[:queued]).find_each(&:execute_later)
    end

    # Removes the lock files of the runs that finished and that nobody holds (Run::Lock.remove). A run's job removes its
    # own once it ends the run; this sweeps the rest: a run canceled while no job held it, or a job that died before it
    # could.
    def remove_finished_locks
      where(id: Run::Lock.ids, status: STATUSES.values_at(:succeeded, :canceled)).find_each { Run::Lock.remove(it) }
    end

    def define(name, as:, in_person: false, &steps)
      kind = Run::Kind.new(name, as:, in_person:)
      kind.instance_eval(&steps)
      raise ArgumentError, "#{name}: a run's kind has steps" if kind.steps.empty?

      kinds[kind.name] = kind
    end

    # Starts a run of the kind for whoever speaks now, and returns it; its job runs it once the run is committed.
    def start(kind, arguments: {}, prov: nil, source: nil)
      definition = kinds.fetch(kind.to_s) { raise ArgumentError, "no run kind #{kind}" }
      Autonomy::Policy.authorize(definition.as, action: "run_launched")
      refuse_unless_in_person definition

      transaction do
        create!(kind: definition.name, arguments:, presence: Current.presence, actor_kind: Current.actor_kind,
          actor_name: Current.actor_name, quote: Current.quote).tap do |run|
          definition.steps.each.with_index { |step, position| run.steps.create!(position:, key: step.key, label: definition.label(step.key)) }
          run.track_event :launched, prov:, source:, particulars: { kind: run.kind }
          run.execute_after_commit
        end
      end
    end

    def title_of(kind)
      I18n.t("runs.kinds.#{kind}.title", default: I18n.t("runs.unknown_kind"))
    end

    # A kind declared `in_person` (Run::Kind) is the owner's in his own session: not an agent's, relaying him or not.
    def refuse_unless_in_person(definition)
      if definition.in_person? && Current.voice != "owner"
        raise Brain::Error::ForbiddenPresence, I18n.t("runs.refusals.in_person", title: definition.title)
      end
    end
  end

  def definition
    self.class.kinds[kind]
  end

  def title
    self.class.title_of(kind)
  end

  # The connected agent a run of Brain's starts (`question_resume`, `auto_sync`): the one its arguments name.
  def harness
    Harness.find_by(id: arguments["harness"])
  end

  # The run's id as Brain 2 named one (`run-<id>`): what the prompt tells the agent, and what a question carries as its
  # run, so a later answer resumes this run's session.
  def code
    "run-#{id}"
  end

  # The session the agent opened in this run, as its output named it (Harness::Session): what a later answer resumes
  # (`--resume`). nil for a run that is not an agent's, or whose agent gave none.
  def session
    arguments["session"]
  end

  # Keeps the session the agent opened, for the questions of this run to be resumed from (Question#resumable?). The run's
  # own bookkeeping, like its status: its events are the system's journal, and no event of the owner's says it.
  def record_session(session_id)
    update!(arguments: arguments.merge("session" => session_id.to_s)) if session_id.present?
  end

  def active?
    queued? || running?
  end

  def finished?
    succeeded? || canceled?
  end

  def interrupted?
    running? && !Run::Lock.held?(self)
  end

  # What the card shows: the status, or `interrompido` when no process runs a run that says it is running.
  def state
    interrupted? ? INTERRUPTED : status
  end

  # The step the run is on: the one running or failed, else the first still to do.
  def current_step
    steps.find { it.running? || it.failed? } || steps.find(&:pending?)
  end

  # Runs the failed step again, and the rest after it; the steps done stay done. A second retry finds the run no longer
  # failed and does nothing. Answers whether it retried.
  def retry(prov: nil, source: nil)
    authorize_for :retried

    transaction do
      reload

      if failed?
        step = steps.find(&:failed?)
        step.reset
        update!(status: STATUSES[:queued], attempts: attempts + 1)
        track_event :retried, prov:, source:, particulars: { kind:, step: step.key, attempt: attempts }
        execute_after_commit
        true
      else
        false
      end
    end
  end

  # Takes up an interrupted run at the step it was on (see the class comment). A run that is not interrupted (another
  # process holds it, or it is not running) is left alone. Answers whether it resumed.
  def resume(prov: nil, source: nil)
    authorize_for :resumed

    transaction do
      reload

      if interrupted?
        update!(status: STATUSES[:queued])
        track_event :resumed, prov:, source:, particulars: { kind:, step: current_step&.key, attempt: attempts }
        execute_after_commit
        true
      else
        false
      end
    end
  end

  # Stops the run before its next step; a step already running ends first, as steps never stop halfway. The step of an
  # interrupted run goes back to to-do, as no process will end it. A run that ended is left alone. Answers whether it
  # canceled.
  def cancel(prov: nil, source: nil)
    authorize_for :canceled

    transaction do
      reload

      if finished?
        false
      else
        steps.select(&:running?).each(&:reset) if interrupted?
        update!(status: STATUSES[:canceled], finished_at: Time.current)
        track_event :canceled, prov:, source:, particulars: { kind:, step: current_step&.key, attempt: attempts }
        true
      end
    end
  end

  # The job's work (Run::ExecutionJob): holding the run's lock, each unfinished step in turn, journaled before and after,
  # until one fails, the run is canceled, or none is left. A run it leaves finished no longer needs its lock file.
  def execute_now
    Run::Lock.hold(self) do
      while (step = begin_next_step)
        finish step, failure: perform(step)
      end
    end

    Run::Lock.remove(self) if reload.finished?
  end

  def execute_later
    Run::ExecutionJob.perform_later(self)
  end

  # Enqueues the job once the transaction that asked for it commits, so the job never reads the run as it was before.
  def execute_after_commit
    @execute_after_commit = true
  end

  private
    def authorize_for(verb)
      action = "run_#{verb}"
      raise Brain::Error::Validation.new(I18n.t("runs.refusals.unknown_kind", action:), field: "kind") unless definition

      Autonomy::Policy.authorize(definition.as, action:)
      self.class.refuse_unless_in_person(definition) unless verb == :canceled
    end

    # Journals the next step as running and answers it, or nil when there is none to run: the run ended, failed or was
    # canceled, or its interrupted step is not idempotent, which then stops as failed for the owner to decide.
    def begin_next_step
      as_the_system do
        transaction do
          reload
          next unless queued? || running?

          step = steps.reject(&:done?).first
          next if step.nil? || step.failed?

          if step.running? && !definition&.[](step.key)&.idempotent
            step.fail_with I18n.t("runs.failures.interrupted")
            update!(status: STATUSES[:failed])
            track_event :failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts, interrupted: true }
            next
          end

          step.start
          update!(status: STATUSES[:running])
          track_event :step_started, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
          step
        end
      end
    end

    # The step's work, under its starter's voice; answers the message of its failure, or nil.
    def perform(step)
      work = definition&.[](step.key)&.work or raise Failure, I18n.t("runs.failures.unknown_step")

      Current.set(presence:, actor_kind:, actor_name:, quote:) { work.call(self) }
      nil
    rescue Failure => failure
      failure.message
    rescue => error
      Rails.error.report(error, handled: true, context: { run: id, kind:, step: step.key })
      I18n.t("runs.failures.unexpected")
    end

    def finish(step, failure:)
      as_the_system do
        transaction do
          reload

          if failure && canceled?
            # The cancel stopped the run already: the step that was running ended in an error, and the run stays canceled.
            # The drawer words it apart, by run_failed's `canceled` variant (activities.variants).
            step.fail_with failure
            touch
            track_event :failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts, canceled: true }
          elsif failure
            step.fail_with failure
            update!(status: STATUSES[:failed])
            track_event :failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
          elsif step == steps.last && !canceled?
            step.finish
            update!(status: STATUSES[:succeeded], finished_at: Time.current)
            track_event :succeeded, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
          else
            step.finish
            touch
            track_event :step_done, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
          end
        end
      end
    end

    def as_the_system(&)
      Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil, lent_voice: nil, caller_voice: nil, &)
    end

    # A finished run's lock file goes once committed, unless its job still holds it; that job removes it as it ends.
    def remove_lock
      Run::Lock.remove(self)
    end

    def enqueue_execution
      @execute_after_commit = false
      execute_later
    end

    # The run's page and any card of it follow on the run's own stream (live_job); the events' refresh covers the rest.
    # The change is committed: a socket that fails is reported, never raised to the writer.
    def broadcast_progress
      broadcast_refresh_to self
    rescue => error
      Rails.error.report(error, handled: true, context: { run: id })
    end
end

# The fake job of the pattern (P3-06): three steps that touch nothing, the second failing on the first attempt, so the
# owner sees ✗, Tentar de novo and ✓. Development's styleguide starts it (Dev::RunsController); `pause` (seconds, at
# most 3) slows each step so a person can watch it, and tests leave it at 0.
Run.define :demo, as: :owner_act do
  pause = ->(run) { sleep run.arguments["pause"].to_f.clamp(0, 3) }

  step(:request, idempotent: true) { |run| pause.(run) }
  step(:source, idempotent: true) do |run|
    pause.(run)
    raise Run::Failure, I18n.t("runs.kinds.demo.failures.source") if run.attempts == 1
  end
  step(:record, idempotent: true) { |run| pause.(run) }
end
