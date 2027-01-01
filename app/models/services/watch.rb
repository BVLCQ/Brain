# Brain's watch over the services its extensions need (spec/01 §6, B-04, B-07), every 5 minutes (config/recurring.yml):
# today the memory runtime (Memory::Runtime), when memory is on with its provider. It looks, and changes nothing, unless
# what it finds is safe to fix alone:
#
# - all well: it notes when it looked, in the runtime's state file, and nothing else: no job, no event, no line in the
#   drawer;
# - Brain's own server stopped while the container runtime runs, or the local decider the owner installed stopped (a
#   restart of the Mac stops it): it starts the repair that starts it again, a live job the drawer lists, once per stop.
#   Starting Brain's own container, or the decider it installed, installs, downloads and asks nothing;
# - anything else (the runtime or LM Studio off, the server unhealthy, something missing, the decider not installed):
#   it leaves the problem for Saúde, whose card offers the repair to the owner. It never installs, pulls, prompts or
#   touches LM Studio by itself.
#
# - with the memory in a server that is not Brain's (P5-14), it asks that one how it is, and only notes it: there is nothing here to
#   repair, and this computer's server is not started.
#
# It stays out of the way of a memory or decider job that is running (a second one would race the first on the same
# folder and port) and of a worker holding the server's lock: it looks again in 5 minutes. A job a restart interrupted
# is no longer running: it waits for the owner, and the watch looks. It speaks as the system (Services::WatchJob).
class Services::Watch
  # The repairs the watch starts by itself.
  SAFE_REPAIRS = %w[ start_server decider_start ].freeze

  def self.run(runtime: Memory::Runtime.new)
    new(runtime).run
  end

  def initialize(runtime)
    @runtime = runtime
  end

  def run
    if !memory_on?
      # With memory off, one fact of this machine is still Brain's business: a local decider's server the owner
      # no longer chose, still holding its lock. It is noted for Saúde, which offers the stop; nothing starts.
      problem, repair = @runtime.decider.diagnose
      note(problem: nil, repair: nil, off: true, decider: ({ "problem" => problem, "repair" => repair } if problem))
    elsif Memory.elsewhere?
      problem, repair = @runtime.decider.diagnose
      Memory::OtherServer.watch(decider: ({ "problem" => problem, "repair" => repair } if problem))
    elsif !busy?
      follow_the_server
      diagnosis = @runtime.diagnose
      note(problem: diagnosis.problem, repair: diagnosis.repair, run: start_safe_repair(diagnosis))
    end
  end

  private
    # A memory started over and cut in the middle (#406): Brain's record follows the server there is. Docker off, it waits.
    def follow_the_server
      Memory::Renewal.follow(@runtime)
    rescue Run::Failure
      nil
    end

    def memory_on?
      Memory.mode != "none" && Memory.provider.present?
    end

    def busy?
      Memory::Runtime::Kinds.running? || @runtime.lock.held?
    end

    # Once per stop: a server or decider still stopped after the watch's own repair failed is the owner's to look at.
    def start_safe_repair(diagnosis)
      if SAFE_REPAIRS.include?(diagnosis.repair)
        earlier = @runtime.state.watch
        if earlier["problem"] == diagnosis.problem && earlier["run"].present?
          earlier["run"]
        else
          Run.start(Memory::Runtime::Kinds.for_repair(diagnosis.repair), prov: "sistema").id
        end
      end
    end

    def note(problem:, repair:, run: nil, off: false, decider: nil)
      note = { "checked_at" => Time.current.iso8601, "problem" => problem, "repair" => repair, "run" => run,
        "off" => (true if off) }.compact
      # A decider entry that is gone is cleared, not dropped: an old one must not outlive the fact it named.
      @runtime.state.update(watch: note.merge("decider" => decider))
    end
end
