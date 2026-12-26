# "Conferir a máquina" (the setup's A máquina, P8-04f): a live job that reads this computer and changes nothing on it. The
# login service, the disk and the clock are Saúde's own checks, in its words; the container is asked of the memory's
# runtime, and only while the memory is on. A finding to look at is a warning, and the job goes on.
#
# Defined when the app is prepared (config/initializers/setup.rb), so `Run.start` knows it before anything loads this file.
module Setup::MachineCheck
  extend self

  KIND = "setup_machine_check"

  def define
    Run.define KIND, as: :owner_act, in_person: true, alone: "setup.machine_checks.create.running" do
      step(:service, idempotent: true) { Setup::MachineCheck.read(:service) }
      step(:container, idempotent: true) { Setup::MachineCheck.container }
      step(:disk, idempotent: true) { Setup::MachineCheck.read(:disk) }
      step(:clock, idempotent: true) { Setup::MachineCheck.read(:clock) }
    end
  end

  # The run, or nil while one is under way: the look and the start are one transaction, so two presses start one. One that
  # failed, or that Brain's own stop cut short, is given up for the new one; one he canceled is waited for while its step ends.
  def start
    Run.transaction do
      before = last
      next if under_way?(before) || Run.at_work(KIND)

      before&.cancel unless before&.finished?
      Run.start(KIND.to_sym)
    end
  end

  def under_way?(run)
    !run.nil? && run.active? && !run.interrupted?
  end

  def last
    Run.where(kind: KIND).order(:id).last
  end

  def read(check)
    finding = Health::Checks.public_send(check)
    raise Run::Warning, finding.cause if finding.problem?

    finding.cause
  end

  def container
    raise Run::Skipped, words(:unneeded) unless Memory.provider

    runtime = Memory::Runtime.new.container_runtime
    raise Run::Warning, words(:missing) unless runtime.installed?
    raise Run::Warning, words(:stopped) unless runtime.running?

    words(:running)
  end

  private
    def words(state)
      I18n.t(state, scope: "setup.machine.container")
    end
end
