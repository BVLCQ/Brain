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

  extend self

  def define
    Run.define :memory_install, as: :owner_act do
      step(:runtime, idempotent: true) { Memory::Runtime.new.install_runtime }
      step(:runtime_start, idempotent: true) { Memory::Runtime.new.start_runtime }
      step(:lm_studio, idempotent: true) { Memory::Runtime.new.install_lm_studio }
      step(:model, idempotent: true) { Memory::Runtime.new.download_model }
      step(:lm_studio_start, idempotent: true) { Memory::Runtime.new.start_lm_studio }
      step(:image, idempotent: true) { Memory::Runtime.new.pull_image }
      step(:server, idempotent: true) { Memory::Runtime.new.start_server }
      Memory::Runtime::Kinds.verify_steps(self)
    end

    Run.define :memory_verify, as: :owner_act do
      Memory::Runtime::Kinds.verify_steps(self)
    end

    REPAIR_KINDS.each do |repair, name|
      Run.define name, as: :owner_act do
        step(:repair, idempotent: true) { Memory::Runtime.new.repair(repair) }
        Memory::Runtime::Kinds.verify_steps(self)
      end
    end
  end

  def verify_steps(kind)
    VERIFY.each { |check| kind.step(check, idempotent: true) { Memory::Runtime.new.check(check) } }
  end

  # The kinds' names, as Run stores them.
  def names
    [ "memory_install", "memory_verify", *REPAIR_KINDS.values ]
  end

  # Whether a memory job is under way: waiting, or running in a process that holds it. One a restart interrupted waits
  # for the owner's Continuar and keeps nobody out.
  def running?
    Run.where(kind: names, status: Run::STATUSES.values_at(:queued, :running)).any? { !it.interrupted? }
  end

  # The job that does the watch's repair: the install, or the repair of that name.
  def for_repair(repair)
    repair.to_s == "install" ? "memory_install" : REPAIR_KINDS.fetch(repair.to_s)
  end
end
