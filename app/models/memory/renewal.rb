# The way out of a memory server too old to start (#406, spec/05 §1): Atualizar keeps a copy the server itself writes, so with a server
# that does not answer there is none to keep, and Reparar only recreates the version that does not start. What Brain fed
# the memory it still has (memory is derived, H-02), so this starts this Brain's version with an empty one and sends it
# everything again. The old memory's volumes are not opened, moved or removed: they stay until the owner removes them.
#
# It is offered in Atualizar's place, by the same button and gate, only once a start of the old version was seen to fail
# (`due?`), and it tries that start one last time first: a server that was only slow, or whose container runtime was
# off, comes back with its memory whole, and nothing changes. LM Studio is started before either, as the install does.
#
# Until the new version passes its checks, a failure goes back to the old one, with its volumes and Brain's account of them
# (`or_go_back`). What the server is comes from Docker, never from what was meant: with Docker off, or a process ended, in the middle,
# either container may be the one there, so the runtime's record and Brain's account follow the one that is (`follow`), and until
# the new memory is settled nothing is handed to it.
class Memory::Renewal
  # The jobs that start the server, and what each says when it is the server that does not come up. Anything else (Docker off, a full
  # disk, a busy port) says nothing of its version.
  STARTS = (Memory::Runtime::Kinds.names - %w[ memory_verify memory_slot_test memory_sync memory_rebuild memory_update memory_renew ]).freeze
  FAULTS = %w[ server_unhealthy timed_out ].freeze

  class << self
    # Whether a server too old to start is what he has. The caller asks the server first; with the vectors it needs away (LM Studio
    # off), nothing says that its version is to blame.
    def due?
      seen_to_fail? && Memory::Runtime.new.embeddings_problem.nil?
    end

    # The same by Brain's records alone, with nothing asked of the machine: whether the last start of a server of another version
    # ended with it not coming up, whether or not he canceled that job after.
    def seen_to_fail?
      Memory::Runtime.new.outdated? && !!last_start&.steps&.any? { it.failed? && (it.key == "health" || fault?(it.message)) }
    end

    # The record and the account of the server Docker has, while a memory started over is not settled: the watch, a start and this job
    # ask it first. Without one, Docker is not asked.
    def follow(runtime = Memory::Runtime.new)
      runtime.follow { Memory::Document.take_over(it) } if runtime.unfinished?
    end

    # Once any job's checks pass, the server that passed them is his memory, and what the sync held for it goes.
    def settle(runtime = Memory::Runtime.new)
      follow(runtime)
      Memory::Sync.request_later if runtime.settle
    end

    def fault?(words)
      FAULTS.any? { I18n.t(it, scope: "memory.runtime.failures") == words }
    end

    private
      def last_start
        Run.where(kind: STARTS).includes(:steps).order(:id).last
      end
  end

  def initialize(run, runtime: Memory::Runtime.new)
    @run = run
    @runtime = runtime
  end

  # --- 1. LM Studio, which either version needs to start: with it off, the old one would only look too old
  def ready_embeddings
    @runtime.ready_embeddings
    nil
  end

  # --- 2. The old version, once more
  def try_old
    refuse_presence!
    self.class.follow(@runtime)
    raise Run::Failure, came_up if @runtime.outdated? && old_starts?

    I18n.t("runs.kinds.memory_renew.results.old")
  end

  # --- 3. The version Brain pins, before anything changes
  def pull
    @runtime.pull_image(image: Memory::Runtime::Compose::PINNED_IMAGE)
    nil
  end

  # --- 4. The empty memory
  #
  # Brain's account of what the server holds goes before it, so that no start of the new one, this or a later repair, finds
  # documents called stored that it never got; and again after, for a sync the old server may have answered between the two. Taken up again
  # after another job settled the new one, it has nothing to leave, and the account stays.
  def start
    refuse_presence!
    ready_embeddings
    self.class.follow(@runtime)
    raise Run::Failure, came_up if @runtime.outdated? && answers?

    @runtime.set_aside(job: @run.id, documents: Memory::Document.order(:id).map(&:attributes))
    left = or_go_back do
      @runtime.start_over { Memory::Document.take_over([]) }.tap { Memory::Document.take_over([]) if @runtime.unfinished? }
    end

    I18n.t("runs.kinds.memory_renew.results.server", volumes: left.to_sentence)
  end

  # --- 5. The verify sequence, a check at a time. Tried again after the way back, or with another server here, it starts the new
  # version first.
  def check(name)
    self.class.follow(@runtime)
    start if @runtime.outdated? || @runtime.strayed?
    or_go_back { @runtime.check(name) }
  end

  # --- 6. Everything again, by the LLM he said yes to, in that plan and at that cost, or by none. What a store leaves waiting, the usual
  # sync takes up. A Brain 2 imported while the job was cut was not in that plan (Brain2::Import).
  def send_all
    start if @runtime.strayed?
    self.class.settle(@runtime)
    report = Memory::Sync.new.refill(agreed: (@run.arguments["agreed"] unless Brain2::Import.since?(@run.created_at)), run: @run.id)
    Memory::Sync.request_later if report.pending.positive?
    [ Memory::SetupJobs.sync_report(report, kind: "memory_renew"), Memory::Reading.new.in_short ].compact.join(" ")
  end

  private
    # As the update refuses it (Memory::Update): a retry in another voice finds this.
    def refuse_presence!
      if Current.presence == "unattended"
        raise Brain::Error::ForbiddenPresence, I18n.t("events.refusals.unattended", action: "memory_updated")
      elsif !Current.owner_voice?
        raise Brain::Error::GateRequired, I18n.t("memory.update.owner_required")
      end
    end

    # The old version is made again as it was, whether or not it gets well: what matters is that nothing of it was lost. It is said to
    # be back only once Docker shows it; otherwise the record stays with the new one, and the next look settles which is there.
    def or_go_back
      yield
    rescue Run::Failure => failure
      raise unless @runtime.going_back?

      came_back = unless_it_fails { old_starts?(back: true) }
      unless_it_fails { self.class.follow(@runtime) }
      key = if @runtime.unfinished? then "not_back"
      else came_back ? "went_back_well" : "went_back"
      end
      raise Run::Failure, I18n.t(key, scope: "runs.kinds.memory_renew.failures", why: failure.message)
    end

    # What answered in place of a server too old to start. It is his old memory, whole, unless a memory started over is not settled: then
    # it is the empty one of a Brain that pinned another version.
    def came_up
      I18n.t(@runtime.unfinished? ? "new_came_up" : "came_back", scope: "runs.kinds.memory_renew.failures")
    end

    def answers?
      !@runtime.strayed? && unless_it_fails { @runtime.check("health").then { true } }
    end

    def unless_it_fails
      yield
    rescue Run::Failure
      nil
    end

    def old_starts?(back: false)
      @runtime.start_server(recreate: true, back:)
      true
    rescue Run::Failure => failure
      self.class.fault?(failure.message) ? false : raise
    end
end
