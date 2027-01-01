# Memória (B-04, P-09, spec/08 §4): how he wants memory to run, as Configurações › Memória keeps it (MemorySetup), and where
# the job that puts it on this computer stands. Nothing here is stored: it is read from his choice, from the last job that
# changes the server, and from what the runtime keeps of a server it once started.
#
# Two questions, each with its own answer. Whether the step is done (`#settled?`): he chose to have none, or what he chose was
# installed and checked, which the list of steps, Visão geral and the resume read, with nothing asked of the server. Where it
# stands now (`#standing`): what the page says and Continuar goes by, which asks an installed server whether it answers.
class Setup::MemoryChoice
  # The jobs that end by checking the whole of memory. A sync, a rebuild or a slot's test says nothing of the install, and an
  # update that failed went back to the server it found: Configurações › Memória tells those.
  JOBS = (Memory::Runtime::Kinds.names - %w[ memory_slot_test memory_sync memory_rebuild memory_update ]).freeze

  # The failures of what an earlier step installs: a job resumed at the step that failed meets them again.
  EARLIER = %i[ runtime_missing lm_studio_missing ].freeze

  def setup
    @setup ||= MemorySetup.current
  end

  # Whether he chose: memory has a default mode, which is no choice of his.
  def chosen?
    setup.mode_chosen?
  end

  def off?
    chosen? && setup.mode == "none"
  end

  # The last job that changes the server, or nil.
  def run
    @run ||= Run.where(kind: JOBS).includes(:steps).order(:id).last
  end

  def settled?
    off? || setup.elsewhere? || (chosen? && installed?)
  end

  def under_way?
    run.present? && run.active? && !run.interrupted?
  end

  # Where it stands, for the page's words: a key of `setup.memory.standings`. A job at work comes first, whatever he chose
  # since: it is what is happening.
  def standing
    @standing ||=
      if under_way? then :under_way
      elsif !chosen? then :unchosen
      elsif off? then :off
      elsif setup.elsewhere? then :elsewhere
      elsif setup.unsupported then :unsupported
      elsif run&.interrupted? then :interrupted
      elsif run&.failed? then :failed
      elsif run&.canceled? then :canceled
      elsif !installed? then :waiting
      elsif answers? then :working
      else :down
      end
  end

  # Whether Instalar is offered: a job of its own, from the first step, with what he chose by now. Never over a server of another
  # version (`outdated?`): nothing here would move it to this Brain's, only Atualizar does, which loses nothing that is here.
  def installable?
    standing.in?(%i[ waiting canceled failed ]) && !outdated?
  end

  # Whether Tentar de novo helps: it resumes the job that failed at the step that failed. So not after he changed his choice, a key
  # included, which the steps before it have read already, nor when what is missing is an earlier step's to install, nor
  # over a server of another version, as Instalar.
  def retryable?
    standing == :failed && !changed? && !failure.in?(EARLIER) && !outdated?
  end

  # His choice is not the one the last job began with.
  def changed?
    run.present? && [ setup.updated_at, Credential.where("key LIKE 'memory.%'").maximum(:updated_at) ].compact.max > run.created_at
  end

  # The server here runs another image than the one this Brain pins.
  def outdated?
    Memory::Runtime.new.outdated?
  end

  # Why the last job failed, by the words Brain has for it (`memory.runtime.failures`, or `problems` where the server waited for LM
  # Studio); nil for a reason of somebody else's.
  def failure
    message = run.steps.find(&:failed?)&.message
    I18n.t("memory.runtime.failures").key(message) || I18n.t("memory.runtime.problems").key(message)
  end

  # What to do about the failure, a key of `setup.failure.advice`: each names only what the card has.
  def advice
    if outdated? then :outdated
    elsif changed? then :changed
    elsif failure == :server_unhealthy && setup.mode == "embed" then :server_unhealthy_embed
    elsif I18n.exists?("setup.failure.advice.#{failure}") then failure || :other
    else :other
    end
  end

  # Another job of memory's or of the decider's at work, which this page does not show and which keeps his changes waiting.
  def other_job
    unless under_way?
      Run.where(kind: Memory::Runtime::Kinds.names + Memory::Runtime::Kinds.decider_names, status: Run::STATUSES.values_at(:queued, :running))
        .order(:id).reject(&:interrupted?).last
    end
  end

  # What leaves this computer, and to where (P-10).
  def leaving
    @leaving ||= setup.leaving
  end

  # Starts the install he pressed for, once: a second press or tab finds the first one, or the end of one he canceled.
  def install
    unless chosen? && !off?
      raise Brain::Error::Validation.new(I18n.t("setup.memory.refusals.nothing_to_install"), field: "mode")
    end
    raise Brain::Error::Validation.new(setup.unsupported, field: "mode") if setup.unsupported
    raise Brain::Error::Validation.new(I18n.t("setup.memory.refusals.outdated"), field: "mode") if outdated?

    Run.start(:memory_install)
  end

  private
    # The last job ended well, and it was on this computer: a restored Brain brings the job's record, never its server.
    def installed?
      run.present? && run.succeeded? && Memory::SetupJobs.server_started?
    end

    def answers?
      Memory::Runtime.new.check("health")
      true
    rescue Run::Failure
      false
    end
end
