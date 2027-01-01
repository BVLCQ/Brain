# The memory runtime's live jobs (B-04, E-12, spec/05 §1): the install, the verify sequence and one job per repair,
# each an owner act (ADR-0003) whose steps call Memory::Runtime. Brain's own watch (Services::Watch) speaks as the
# system, which may start the one repair it runs by itself.
#
# Every step finds its own work done and does nothing more (detection first, an upsert, a `compose up`), so each is
# idempotent, and a run a restart interrupted is taken up again at the step it was on (Continuar). A step that is about
# to make the system ask the owner something (his password, an approval) says so in its label, which the card shows as
# soon as the step is journaled as running, before the command that makes the system ask.
#
# Defined when the app is prepared (config/initializers/memory_runtime.rb), so `Run.start` knows them before anything
# else loads this file.
module Memory::Runtime::Kinds
  VERIFY = Brain::Extensions::MemoryProvider::CHECKS

  # Each repair's job (Memory::Runtime::REPAIRS), by the name Run stores.
  REPAIR_KINDS = {
    "start_runtime" => "memory_repair_start_runtime", "start_server" => "memory_repair_start_server",
    "pull" => "memory_repair_pull", "recreate" => "memory_repair_recreate", "rollback" => "memory_repair_rollback",
    "port" => "memory_repair_port", "start_lm_studio" => "memory_repair_start_lm_studio", "model" => "memory_repair_model"
  }.freeze

  # The local decider's (Memory::Runtime::Mlx, P5-08): its install, its verify, one job per repair and its stop,
  # the repairs each ending in one real judgement asked of it. Named apart from the memory server's, as they check
  # the decider, not Hindsight. The port repair needs the stop (ADR-0020 item 5): moving without it would leave
  # the old server running, with its copy of the model in memory.
  DECIDER_REPAIR_KINDS = {
    "decider_start" => "decider_repair_start", "decider_model" => "decider_repair_model",
    "decider_packages" => "decider_repair_packages", "decider_port" => "decider_repair_port"
  }.freeze

  # The two that send everything again, by a yes to what was here when he read the cost: neither works beside an import of a Brain 2,
  # whose documents were not in it (Brain2::Import).
  REMAKES = %w[ memory_rebuild memory_renew ].freeze

  # The jobs of the banks, wherever they are; every other of the memory's is of the server on this computer, which nobody touches while the
  # memory is in another (P5-14).
  ANYWHERE = %w[ memory_sync memory_rebuild memory_slot_test ].freeze

  # Those that send his texts, each for the server it was started for and no other (Memory::Sync::Errand).
  SENDERS = %w[ memory_sync memory_rebuild ].freeze

  extend self

  def define
    define_server
    define_decider
  end

  def define_server
    define_job :memory_install do
      step(:runtime, idempotent: true) { Memory::Runtime.new.install_runtime }
      step(:runtime_start, idempotent: true) { Memory::Runtime.new.start_runtime }
      step(:lm_studio, idempotent: true) { Memory::Runtime.new.install_lm_studio }
      step(:model, idempotent: true) { Memory::Runtime.new.download_model }
      step(:lm_studio_start, idempotent: true) { Memory::Runtime.new.start_lm_studio }
      step(:image, idempotent: true) { Memory::Runtime.new.pull_image }
      step(:server, idempotent: true) { Memory::Runtime.new.start_server }
      Memory::Runtime::Kinds.verify_steps(self)
    end

    define_job :memory_verify do
      Memory::Runtime::Kinds.verify_steps(self)
    end

    # The settings' apply (P5-10a, spec/05 §7 "every apply on this screen is a live job"): after the owner's configure
    # saved (the consent and the keys, in his request — a pasted key never rides a run's arguments), the server is
    # recreated with the new settings — the env file is written just before — and the verify sequence asks the new
    # setup. The recreate is the repair of the same name; the undo is the owner's next choice (the previous vendor's
    # key does not come back, as Configurable declares).
    define_job :memory_apply do
      step(:recreate, idempotent: true) { Memory::Runtime.new.repair("recreate") }
      Memory::Runtime::Kinds.verify_steps(self)
    end

    # A slot's test (spec/05 §7): the probe that exists for it — through the server's own checks, or, for the decider,
    # one real judgement asked of it. A slot the mode does not run has no probe, and the starter is refused before the
    # run exists (Memory::SetupJobs).
    define_job :memory_slot_test do
      step(:server, idempotent: true) { Memory::SetupJobs.reach_server(it) }
      step(:probe, idempotent: true) { Memory::SetupJobs.probe(it) }
    end

    # The banks' sync asked now (P5-10b, spec/05 §7): the same run the debounce and the Auto-sync ask, on a card.
    # Its rows are bookkeeping — no event, whatever voice asked — and the numbers the step answers are the report's.
    define_job :memory_sync do
      step(:sync, idempotent: true) { Memory::SetupJobs.sync_report(Memory::Sync.new(errand: Memory::Sync::Errand.of(it)).run) }
    end

    # The rebuild (P5-10b, spec/05 §2): clear the banks, send everything again. The step refuses what the owner did
    # not confirm — a corpus that changed since the preview, an unattended voice, memory off — each in words, and
    # nothing is wiped before the refusal. The model's refusals become the run's own failure words.
    define_job :memory_rebuild do
      step(:rebuild, idempotent: true) do
        report = Memory::Sync.new(errand: Memory::Sync::Errand.of(it)).rebuild(digest: it.arguments["digest"], run: it.id)
      rescue Brain::Error => error
        raise Run::Failure, error.message
      else
        Memory::SetupJobs.sync_report(report, kind: "memory_rebuild")
      end
    end

    # The server's Reparar (P5-10b, spec/05 §1): what the runtime's own diagnose names, then the verify sequence —
    # the same shape every repair's job has. Nothing to fix is a skip that says so; a missing runtime is never
    # installed by a Reparar press (the installer may ask the owner's password): the step says what installing is.
    define_job :memory_repair do
      step(:repair, idempotent: true) { Memory::SetupJobs.repair_diagnosed }
      Memory::Runtime::Kinds.verify_steps(self)
    end

    # The memory server's update (P5-10g, spec/05 §1): the memory bank's archive and the knowledge bank's listing kept
    # in the data folder first, then the pin pulled and the server recreated on it, then both banks checked document by
    # document; a failure after the recreate rolls the server back and restores the bank from the archive
    # (Memory::Update). The command that starts it, its gate and its button come with P5-10h. The first step refuses
    # another voice in words, as the rebuild's does.
    define_job :memory_update do
      step(:export, idempotent: true) do |run|
        Memory::Update.new(run).export
      rescue Brain::Error => error
        raise Run::Failure, error.message
      end
      step(:pull, idempotent: true) { |run| Memory::Update.new(run).pull }
      step(:server, idempotent: true) { |run| Memory::Update.new(run).server }
      step(:verify, idempotent: true) { |run| Memory::Update.new(run).verify }
    end

    # The way out of a server too old to start (#406, spec/05 §1; Memory::Renewal): LM Studio first, the old version tried once more,
    # then this Brain's with an empty memory in volumes of its own, checked, and everything sent again. The old volumes stay, and a
    # new version that fails before its checks are over goes back to them.
    define_job :memory_renew do
      Memory::Runtime::Kinds.renewal_step(self, :lm_studio_start) { it.ready_embeddings }
      Memory::Runtime::Kinds.renewal_step(self, :old) { it.try_old }
      Memory::Runtime::Kinds.renewal_step(self, :pull) { it.pull }
      Memory::Runtime::Kinds.renewal_step(self, :server) { it.start }
      VERIFY.each { |check| Memory::Runtime::Kinds.renewal_step(self, check) { it.check(check) } }
      Memory::Runtime::Kinds.renewal_step(self, :send) { it.send_all }
    end

    REPAIR_KINDS.each do |repair, name|
      define_job name do
        step(:repair, idempotent: true) { Memory::Runtime.new.repair(repair) }
        Memory::Runtime::Kinds.verify_steps(self)
      end
    end
  end

  def define_decider
    define_job :decider_install do
      step(:python, idempotent: true) { Memory::Runtime.new.decider.find_python }
      step(:venv, idempotent: true) { Memory::Runtime.new.decider.create_venv }
      step(:packages, idempotent: true) { Memory::Runtime.new.decider.install_packages }
      step(:model, idempotent: true) { Memory::Runtime.new.decider.download_model }
      step(:server, idempotent: true) { Memory::Runtime.new.decider.install_server }
      step(:key, idempotent: true) { Memory::Runtime.new.decider.ensure_key }
      step(:start, idempotent: true) { Memory::Runtime.new.decider.start }
      step(:decide, idempotent: true) { Memory::Decider.new.check }
    end

    define_job :decider_verify do
      step(:decide, idempotent: true) { Memory::Decider.new.check }
    end

    # The stop (P5-10c): one step, done when the lock is free. The system starts it after the owner's choice
    # persisted, and Saúde offers it when a stop failed or a job kept it out; the way back is starting the
    # decider again, and the run's words say so. A server that is not running makes the step say so, skipped.
    define_job :decider_stop do
      step(:stop, idempotent: true) { Memory::Runtime.new.decider.stop }
    end

    DECIDER_REPAIR_KINDS.each do |repair, name|
      define_job name do
        step(:repair, idempotent: true) { Memory::Runtime.new.decider.repair(repair) }
        step(:decide, idempotent: true) { Memory::Decider.new.check }
      end
    end
  end

  # Each is an owner act, and one memory or decider job works at a time (ADR-0020 item 3). The server's are refused, new or taken
  # up again, where his choice cannot run (P5-12): before the first step, so nothing downloads.
  def define_job(name, &)
    server = names.include?(name.to_s)
    here = server && ANYWHERE.exclude?(name.to_s)
    importing = -> { I18n.t("memory.rebuild.importing") if name.to_s.in?(REMAKES) && Brain2::Import.at_work? }
    Run.define(name, as: :owner_act, alone: lambda do |arguments, but|
      (Memory::OtherServer.not_here if here) || (Memory::Sync::Errand.strayed(arguments) if name.to_s.in?(SENDERS)) ||
        (MemorySetup.current.unsupported if server) || Memory::SetupJobs.busy(but:) || importing.call
    end, &)
  end

  # With the last one passed, a memory started over is settled, whichever job checked it (#406).
  def verify_steps(kind)
    VERIFY.each do |check|
      kind.step(check, idempotent: true) do
        Memory::Runtime.new.check(check).tap { Memory::Renewal.settle if check == VERIFY.last }
      end
    end
  end

  # The model's refusals become the run's own failure words, as the rebuild's do.
  def renewal_step(kind, key)
    kind.step(key, idempotent: true) do |run|
      yield Memory::Renewal.new(run)
    rescue Brain::Error => error
      raise Run::Failure, error.message
    end
  end

  # The kinds' names, as Run stores them.
  def names
    [ "memory_install", "memory_verify", "memory_apply", "memory_slot_test", "memory_sync", "memory_rebuild",
      "memory_repair", "memory_update", "memory_renew", *REPAIR_KINDS.values ]
  end

  def decider_names
    [ "decider_install", "decider_verify", "decider_stop", *DECIDER_REPAIR_KINDS.values ]
  end

  # The memory or decider job at work, or nil: waiting, or held by a process, a canceled one's step included. One a
  # restart interrupted waits for the owner's Continuar and keeps nobody out.
  def at_work(but: nil)
    Run.at_work(names + decider_names, but:)
  end

  def running?
    at_work.present?
  end

  # The job that does the watch's repair: an install, or the repair of that name.
  def for_repair(repair)
    case repair.to_s
    when "install" then "memory_install"
    when "decider_install" then "decider_install"
    when "decider_stop" then "decider_stop"
    else REPAIR_KINDS.merge(DECIDER_REPAIR_KINDS).fetch(repair.to_s)
    end
  end
end
