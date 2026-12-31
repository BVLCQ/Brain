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
  # For how long his press on a door waits to be taken up (`waited_too_long`): past it nothing leaves until he presses again.
  PRESS_LASTS = 1.hour

  # The step's work raises this with a PT-BR message the owner can act on.
  class Failure < StandardError; end
  # What a step's work raises to end as something other than a plain ✓ or a failure (Run::Step::STATES): a step that had
  # nothing to do (`Skipped`, with the reason), one that did what it could but needs the owner's eye (`Warning`), and one
  # that left a question for him (`Ask`).
  class Skipped < StandardError; end
  class Warning < StandardError; end
  class Ask < StandardError; end

  has_many :steps, -> { order(:position) }, class_name: "Run::Step", inverse_of: :run

  # The run's own verbs are facts (ADR-0003): whether its starter may start, retry, resume or cancel it is judged first,
  # by its kind's class (authorize_for). Undoing a start cancels the run while it waits its turn (`refuse_undo_of`). A step that failed while the run went on
  # (an isolated kind) is the journal's, like a step's start and end.
  acts :launched, as: :fact, undo: ->(_event, **provenance) { cancel(**provenance) }
  # What he did with what an import left (P9-01d), and not the job's own.
  acts :import_copy_deleted, as: :owner_act, irreversible: "the copy was a temporary one, and all that was in it came from his Brain 2's folder"
  # The switch from Brain 2 and its way back (Brain2::Switch, P9-03a), each a job with a gate of its own.
  acts :brain2_set_aside, as: :owner_act, irreversible: "it stopped another program's routines: Voltar para o Brain 2 puts them back, a job with its own yes"
  acts :brain2_put_back, as: :owner_act, irreversible: "it started another program's routines: Usar o Brain 3 sets them aside again, a job with its own yes"
  acts :retried, :resumed, :canceled, :step_started, :step_done, :step_failed, :failed, :succeeded, as: :fact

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
    #
    # Nothing while a restore is not told: what waits may be the copy's, of another day (Backup::Restore::Outcome asks again).
    def requeue_waiting
      return if Backup::Restore.unsettled?

      where(status: STATUSES[:queued]).find_each(&:execute_later)
    end

    # Closes the runs a restored database brought waiting or halfway (Backup::Restore.arrive): they are of the day of the copy,
    # and none may start by itself in this one. With `untouched_since`, only those nobody touched after that moment.
    def close_restored(untouched_since: nil)
      active = where(status: STATUSES.values_at(:queued, :running))
      active = active.where(updated_at: ..untouched_since) if untouched_since
      active.find_each(&:close_restored)
    end

    # Removes the lock files of the runs that finished and that nobody holds (Run::Lock.remove). A run's job removes its
    # own once it ends the run; this sweeps the rest: a run canceled while no job held it, or a job that died before it
    # could.
    def remove_finished_locks
      where(id: Run::Lock.ids, status: STATUSES.values_at(:succeeded, :canceled)).find_each { Run::Lock.remove(it) }
    end

    # Removes the working folders (Harness::Machine#work_dir) of runs that no process runs: the session's ensure
    # (Harness::Session) takes a folder when the process lives to run it, and this sweeps what a crash left — the
    # round's `run.token` with it. A folder is kept while the run its mark (Harness::Session::RUN_FILE) names is active
    # with a lock held; any other marked folder is Brain's to take. A folder with no mark is never touched: Brain
    # removes only what it can blame a run for.
    def remove_finished_work_dirs
      Harness.machine.work_dirs.each do |work_dir|
        run = marked_run(work_dir)
        next if run.nil? || (run.active? && Run::Lock.held?(run))

        Harness.machine.remove_work_dir(work_dir)
      end
    end

    def define(name, as:, in_person: false, isolated: false, voice: :starter, alone: nil, reads_originals: false, &steps)
      kind = Run::Kind.new(name, as:, in_person:, isolated:, voice:, alone:, reads_originals:)
      kind.instance_eval(&steps)
      raise ArgumentError, "#{name}: a run's kind has steps" if kind.steps.empty?

      kinds[kind.name] = kind
    end

    # Starts a run of the kind for whoever speaks now, and returns it; its job runs it once the run is committed. The demo starts
    # none: they connect agents, install programs and write copies, on the owner's machine. One that may not work beside
    # another is refused while that one is at work, in the transaction that would create it, so two presses start one.
    def start(kind, arguments: {}, prov: nil, source: nil)
      Demo.refuse_inside
      definition = kinds.fetch(kind.to_s) { raise ArgumentError, "no run kind #{kind}" }
      # No work of Brain's or of an agent's starts from a phone, whatever the command says (Q-144 A).
      raise Brain::Error::ForbiddenPresence, I18n.t("autonomy.refusals.phone") if Current.from_a_phone?
      Autonomy::Policy.authorize(definition.as, action: "run_launched")
      refuse_unless_in_person definition

      transaction do
        refuse_beside_another definition, arguments
        record(definition, arguments:, prov:, source:, &:execute_after_commit)
      end
    end

    # Starts a run of the kind inside a step of `round`, which does it there and then (`execute_now`): no job is enqueued. Whoever calls it
    # answers for who may, as the kind's class refuses a voice with nobody present (Doors::Folder::Round, under his standing yes).
    def start_inside(round, kind, arguments: {}, prov: nil, source: nil)
      Demo.refuse_inside
      raise ArgumentError, "a run inside another starts from a step of it" unless Current.run == round && round.running?
      definition = kinds.fetch(kind.to_s)

      transaction do
        refuse_beside_another definition, arguments
        # Running from the start: cut before it began, it reads as interrupted, and not as one that waits in a queue nobody serves.
        record definition, arguments:, prov:, source: source || round.code, status: STATUSES[:running]
      end
    end

    # The run of the kind (or of any of these kinds) still at work: one that waits in the queue, or one a process holds, a
    # canceled one included, whose step goes on until it ends. nil when a new one may start: whoever starts a run beside
    # no other asks this, never the status alone (#382). `but` is the run that asks for itself. Read past the request's query
    # cache, which another process's start never clears.
    def at_work(kind, but: nil)
      uncached do
        where(kind:).where.not(id: but&.id).merge(where(status: STATUSES[:queued]).or(where(id: Run::Lock.ids))).order(id: :desc)
          .find { it.queued? || Run::Lock.held?(it) }
      end
    end

    # What a kind that may not work beside another says while one is at work (Run::Kind's `alone`), a new run and one taken up
    # again alike. SQLite's transactions begin by taking the database to write, so asked inside the one that puts the run to work,
    # no other gets there in between.
    def refuse_beside_another(definition, arguments, but: nil)
      if (words = definition.busy(arguments, but:))
        raise Brain::Error::Validation.new(words, field: "run")
      end
    end

    # Desfazer takes a run out of the queue, and no more: once it began, what its steps did is theirs to undo.
    def refuse_undo_of(event, ignoring: [])
      event.refuse_undo_with(:run_started) if event.action.run_launched? && event.superseded?(ignoring:)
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

  private
    # The run with its steps, and its event, in the voice of whoever starts it. The block has it before it is committed.
    def record(definition, arguments:, prov:, source:, status: STATUSES[:queued])
      create!(kind: definition.name, arguments:, status:, presence: Current.presence, actor_kind: Current.actor_kind,
        actor_name: Current.actor_name, quote: Current.quote).tap do |run|
        definition.steps.each.with_index { |step, position| run.steps.create!(position:, key: step.key, label: definition.label(step.key)) }
        run.track_event :launched, prov:, source:, particulars: { kind: run.kind }
        yield run if block_given?
      end
    end

    # The run a working folder is marked with (Harness::Session::RUN_FILE), or nil when it carries none Brain can read:
    # a folder whose run is not known is never removed.
    def marked_run(work_dir)
      Run.find_by(id: File.read(File.join(work_dir.to_s, Harness::Session::RUN_FILE)).to_i)
    rescue SystemCallError
      nil
    end
  end

  def definition
    self.class.kinds[kind]
  end

  def title
    self.class.title_of(kind)
  end

  # Whether Tentar de novo has something to take up: a run stopped on an error, or an isolated run that went past a failed
  # step (Run::Kind#isolated?). A canceled run has not, whatever its steps say.
  def retryable?
    if definition&.isolated? && succeeded?
      steps.any?(&:failed?)
    else
      failed?
    end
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

  # Keeps the harness the agent step ran on (Harness::AgentStep), so the questions of this run name the agent and can be
  # resumed from (Question#resumable?), as a resumed question's run names its own. The run's own bookkeeping (record_session).
  def record_harness(harness)
    update!(arguments: arguments.merge("harness" => harness.id))
  end

  # Keeps the names of the read tools of his connectors the agent was handed (AutoSync::Connectors), and nothing of what they
  # read. A start that hands none takes none off: what this run asked may still come from what it read before (Question#resumable?).
  # The run's own bookkeeping (record_session).
  def record_connectors(tools)
    update!(arguments: arguments.merge("connectors" => connectors | tools)) if tools.any?
  end

  def connectors = arguments["connectors"].to_a

  # Keeps what the agent step's accounting read (AutoSync::Reading): the keys it pulled and the ones it missed, so
  # Saúde words the round that read nothing by what it missed. The run's own bookkeeping (record_session).
  def record_reading(pulled:, missed:)
    update!(arguments: arguments.merge("reading" => { "pulled" => pulled, "missed" => missed }))
  end

  # Keeps what the memory server's update journaled (Memory::Update): the counts before it, the image the server ran,
  # the archive's size and digest and where it is. The run's own bookkeeping (record_session).
  def record_update(journal)
    update!(arguments: arguments.merge("update" => arguments.fetch("update", {}).merge(journal)))
  end

  # Keeps the draft an agent step answered with (Setup::PlanDraft), and where it stands; nil takes it out. The run's own
  # bookkeeping (record_session).
  def record_draft(draft)
    update!(arguments: arguments.merge("draft" => draft).compact)
  end

  # Keeps the report of a Brain 2 import (Brain2::Import), in the transaction that imports. The run's own bookkeeping
  # (record_session).
  def record_import(report)
    update!(arguments: arguments.merge("report" => report))
  end

  # "Apagar a cópia" (Brain2::Import.delete_copy), on record before the disk is asked. Its line names no folder.
  def record_copy_deletion
    transaction { track_event :import_copy_deleted }
  end

  # What the switch from Brain 2, and its way back, came to, in numbers alone (Brain2::Switch): once for a run, cut or not.
  def record_brain2_set_aside(**numbers)
    transaction { track_event :brain2_set_aside, prov: "declarado", source: "painel", particulars: numbers unless events.exists?(action: "run_brain2_set_aside") }
  end

  def record_brain2_put_back(**numbers)
    transaction { track_event :brain2_put_back, prov: "declarado", source: "painel", particulars: numbers unless events.exists?(action: "run_brain2_put_back") }
  end

  # Keeps the seals of the events a send is about to ask the agent to write (Doors::Calendar::Sending), before it asks: under one yes
  # none of them is asked for twice. The run's own bookkeeping (record_session).
  def record_asked(seals)
    update!(arguments: arguments.merge("asked" => asked | seals))
  end

  def asked = arguments["asked"].to_a

  # Keeps what a round is about to ask the agent to take out of his calendar by itself (Doors::Calendar::Removal), before it asks:
  # `after` is the last run of a door until then, so whoever reads this knows which ones could say what became of each event.
  def record_asked_out(events, door:, after:)
    update!(arguments: arguments.merge("asked_out" => asked_out + events.map { { "door" => door, "after" => after, "event" => it } }))
  end

  def asked_out = arguments["asked_out"].to_a

  def active?
    queued? || running?
  end

  def finished?
    succeeded? || canceled?
  end

  # Asked of the lock, and then of the row again: its job writes how a run ended and only then lets the lock go (#execute_now), so one
  # that was running when it was read may have ended since. With the lock free, what the row says now is final.
  def interrupted?
    running? && !Run::Lock.held?(self) && self.class.uncached { self.class.exists?(id:, status: STATUSES[:running]) }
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
  # failed and does nothing. An isolated run (Run::Kind#isolated?) takes up every step it went past, each once. Refused, as
  # a new one is, while a run it may not work beside is at work. Answers whether it retried.
  def retry(prov: nil, source: nil)
    authorize_for :retried

    transaction do
      reload

      if retryable?
        self.class.refuse_beside_another(definition, arguments, but: self)
        failed_steps = steps.select(&:failed?)
        failed_steps.each(&:reset)
        update!(status: STATUSES[:queued], attempts: attempts + 1)
        track_event :retried, prov:, source:, particulars: { kind:, step: failed_steps.first.key, attempt: attempts }
        execute_after_commit
        true
      else
        false
      end
    end
  end

  # Takes up an interrupted run at the step it was on (see the class comment). A run that is not interrupted (another
  # process holds it, or it is not running) is left alone. Refused, as a new one is, while a run it may not work beside is at
  # work. Answers whether it resumed.
  def resume(prov: nil, source: nil)
    authorize_for :resumed

    transaction do
      reload

      if interrupted?
        self.class.refuse_beside_another(definition, arguments, but: self)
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

  # The system's end for one a restored database brought unfinished (Run.close_restored): no process has it, and the kind may be
  # of an extension that is not here.
  def close_restored
    as_the_system do
      transaction do
        reload
        next unless active?

        steps.select(&:running?).each(&:reset)
        update!(status: STATUSES[:canceled], finished_at: Time.current)
        # The drawer words it apart, by run_canceled's `restored` variant (activities.variants).
        track_event :canceled, prov: "sistema", particulars: { kind:, step: current_step&.key, attempt: attempts, restored: true }
      end
    end
  end

  # The job's work (Run::ExecutionJob): holding the run's lock, each unfinished step in turn, journaled before and after,
  # until one fails, the run is canceled, or none is left. A run it leaves finished no longer needs its lock file.
  def execute_now
    Run::Lock.hold(self) do
      while (step = begin_next_step)
        finish step, outcome: perform(step)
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
      # Taken up again, it does what its own command does: the owner's switch of that one answers too (D-14).
      Autonomy::Policy.authorize_carried(Autonomy::Limits.of_run(self)) unless verb == :canceled || definition.as == "fact"
    end

    # Journals the next step as running and answers it, or nil when there is none to run: the run ended, failed or was
    # canceled, or its step stops as failed for the owner to decide: an interrupted one that is not idempotent, or a door's that
    # waited too long. In an isolated run it is for the journal, as the run goes on to the next.
    def begin_next_step
      as_the_system do
        transaction do
          reload
          next unless queued? || running?

          loop do
            step = steps.reject(&:ended?).first
            break if step.nil?

            if (why = waited_too_long(step) || interrupted_for_good(step))
              step.fail_with I18n.t("runs.failures.#{why}")

              if definition&.isolated?
                track_event :step_failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts, why => true }
                next
              else
                update!(status: STATUSES[:failed])
                track_event :failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts, why => true }
                break
              end
            end

            step.start
            update!(status: STATUSES[:running])
            track_event :step_started, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
            return step
          end

          nil
        end
      end
    end

    # A door's run nobody took up for so long that his press is no longer of now: Brain was off, or the computer slept (ADR-0003, the
    # amendment of 2026-12-30). `updated_at` is when he pressed for one that waits, and when it was last at work for one cut halfway.
    # Only one no step of which ever ran has sent nothing for sure.
    def waited_too_long(step)
      if definition&.as == "door" && updated_at < PRESS_LASTS.ago
        step.pending? && attempts == 1 && steps.none?(&:ended?) ? :waited : :waited_halfway
      end
    end

    def interrupted_for_good(step)
      :interrupted if step.running? && !definition&.[](step.key)&.idempotent
    end

    # The step's work, under the voice its kind gives it (its starter's, or the system's own), answers what the step came
    # to: the state it settles in and the words beside it, a `Failure`'s message, a `Skipped`'s reason, a `Warning`'s, an
    # `Ask`'s, or the String the work returned (a done step's result in words); nil for a plain ✓.
    def perform(step)
      work = definition&.[](step.key)&.work or raise Failure, I18n.t("runs.failures.unknown_step")

      outcome = in_the_steps_voice { work.call(self) }
      outcome.is_a?(String) ? [ :done, outcome ] : nil
    rescue Failure => failure
      [ :failed, failure.message ]
    rescue Skipped => skipped
      [ :skipped, skipped.message ]
    rescue Warning => warning
      [ :warned, warning.message ]
    rescue Ask => ask
      [ :asked, ask.message ]
    rescue => error
      Rails.error.report(error, handled: true, context: { run: id, kind:, step: step.key })
      [ :failed, I18n.t("runs.failures.unexpected") ]
    end

    # Settles the step as its outcome says and journals it. A failure stops the run, unless its kind is isolated: then it is
    # the journal's and the run goes on; either way the run ends `concluído` when its last step ran. A failure after a
    # cancel is recorded as the canceled run's, never as a run that stopped on an error.
    def finish(step, outcome:)
      state, message = outcome

      as_the_system do
        transaction do
          reload

          if state == :failed && canceled?
            # The cancel stopped the run already: the step that was running ended in an error, and the run stays canceled.
            # The drawer words it apart, by run_failed's `canceled` variant (activities.variants).
            step.fail_with message
            touch
            track_event :failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts, canceled: true }
          else
            settle step, state, message

            if state == :failed && !definition&.isolated?
              update!(status: STATUSES[:failed])
              track_event :failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
            elsif steps.all?(&:ended?) && !canceled?
              update!(status: STATUSES[:succeeded], finished_at: Time.current)
              track_event :succeeded, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
            elsif state == :failed
              touch
              track_event :step_failed, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
            else
              touch
              track_event :step_done, prov: "sistema", particulars: { kind:, step: step.key, attempt: attempts }
            end
          end
        end
      end
    end

    def settle(step, state, message)
      case state
      when :failed then step.fail_with message
      when :skipped then step.skip_with message
      when :warned then step.warn_with message
      when :asked then step.ask_with message
      else step.finish(message:)
      end
    end

    def in_the_steps_voice(&)
      if definition&.system_voice?
        Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil, lent_voice: nil, caller_voice: nil, command: nil, &)
      else
        Current.set(presence:, actor_kind:, actor_name:, quote:, &)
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
    def broadcast_progress
      AfterCommit.contain("the live update of Run ##{id}") { broadcast_refresh_to self }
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
