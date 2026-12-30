# "Usar o Brain 3" and "Voltar para o Brain 2" (C-07, N-08, P9-03a; spec/09 §4, ADR-0036; the owner's pick A of `imp-troca`): two live
# jobs, one the other's way back. The switch copies this Brain, sets aside what starts Brain 2 by itself and closes its screen; the way back
# turns this Brain's Auto-sync off and puts everything where it was. Brain 2's folder is never written.
#
# What was taken is told by the disk (Brain2::Aside), and what runs by this computer (Brain2::Computer): the run is only who does it. So
# either job may be taken up after a cut, or given up for the other, at any step.
class Brain2::Switch
  KIND, BACK = KINDS = %w[ brain2_switch brain2_return ].freeze
  # The import whose verdict is one of these did not come out as Brain 2 has it.
  OFF = %w[ differs altered ].freeze

  class << self
    # Only a Brain installed on this computer has a Brain 2 to take the place of, and a home of his to change.
    def available? = Health::Checks.machine.installed? && !Demo.for_show?

    # Why the switch is not offered yet, by a key of the page's, or nil.
    def held
      report = Brain2::Import.report
      if report.nil? || report.comparing? then :no_report
      elsif OFF.include?(report.verdict) then :report_off
      elsif !available? then :not_installed
      end
    end

    # Brain 2 as it is now, for his yes: what is in its folder, and what of this computer is its own.
    def plan
      refuse held if held
      refuse :kept_unread if Brain2::Aside.current&.unread?

      origin = Brain2::Import.origin
      Brain2::Import.at(origin["folder"]) do |folder|
        now = Brain2::Import.asking { it.look(folder) }
        Plan.new(folder:, now:, wrote: now["fingerprint"] != origin["fingerprint"], running: running(folder))
      end
    rescue Brain2::Computer::Refused => refused
      refuse refused
    end

    def way_back
      refuse :not_installed unless available?

      aside = Brain2::Aside.current
      refuse :nothing_kept unless aside&.open?
      refuse :kept_unread if aside.unread?
      refuse :folder_gone unless File.directory?(aside.folder)

      WayBack.new(aside)
    end

    def start(plan) = launch(KIND, "folder" => plan.folder, "fingerprint" => plan.fingerprint)
    def start_back(_way_back) = launch(BACK, {})

    # What of this computer is that Brain 2's now; refused while nobody can say.
    def running(folder, computer: Brain2::Computer.new, now: computer.reading)
      look_at(folder, computer:, now:).tap do |found|
        raise Brain2::Computer::Refused.new(:service_unread, name: found["unread"].first) if found["unread"].any?
        raise Brain2::Computer::Refused.new(:line_unread, name: found["untold"].first.chomp) if found["untold"]&.any?
        raise Brain2::Computer::Refused.new(:screen_unsure) if found["unsure"]
        raise Brain2::Computer::Refused.new(:round_at_work) if found["at_work"]
      end
    end

    # The same, with what nobody can say named and not refused. The extension judges what the Core read, and where an address leads the Core says.
    def look_at(folder, computer:, now: computer.reading)
      Brain2::Import.asking { it.running(folder, **now) { |path| computer.real(path) } }
    end

    def busy(but: nil) = Brain2::Import.busy(but:)
    def at_work?(but: nil) = Run.at_work(KINDS, but:).present?
    def last_run = Run.includes(:steps).where(kind: KINDS).order(id: :desc).first

    def define
      Run.define KIND, as: :owner_act, in_person: true, alone: ->(_arguments, but) { Brain2::Switch.busy(but:) } do
        step(:copy, idempotent: true) { |run| Brain2::Switch.new(run).copy }
        step(:stop, idempotent: true) { |run| Brain2::Switch.new(run).stop }
        step(:record, idempotent: true) { |run| run.record_brain2_set_aside(**Brain2::Switch.numbers) }
      end
      Run.define BACK, as: :owner_act, in_person: true, alone: ->(_arguments, but) { Brain2::Switch.busy(but:) } do
        step(:quiet, idempotent: true) { |run| Brain2::Switch.new(run).quiet }
        step(:put_back, idempotent: true) { |run| Brain2::Switch.new(run).put_back }
        step(:record, idempotent: true) { |run| run.record_brain2_put_back(**Brain2::Switch.numbers) }
      end
    end

    # What the last switch took, for the History: how many, and no name.
    def numbers = Brain2::Aside.current.then { { services: it.services.size, lines: it.lines.size } }

    # In his words: a refusal of the page's own by its key, or what this computer did not let Brain do.
    def refuse(reason)
      message = reason.is_a?(Symbol) ? I18n.t(reason, scope: "brain2_switch.refusals") : words(reason)
      raise Brain::Error::Validation.new(message, field: "run")
    end

    def words(refused) = I18n.t(refused.reason, scope: "brain2_switch.failures", name: refused.name)

    private
      # The other one, or this one, left unfinished by a cut or a failure, gives way: Continuar on it later would undo what this does. The
      # start is on record first, as his approval is of it (Gateable).
      def launch(kind, arguments)
        Run.transaction do
          Run.start(kind, arguments:, prov: "declarado", source: "painel").tap do |started|
            left = Run.where(kind: KINDS, status: Run::STATUSES.values_at(:running, :failed)).where.not(id: started.id)
            left.each { it.cancel(prov: "declarado", source: "painel") }
          end
        end
      end
  end

  def initialize(run, computer: Brain2::Computer.new)
    @run, @computer = run, computer
  end

  # A copy of this Brain in his folder, before anything changes: one that ended well for this run is not made again.
  def copy
    made = Run.find_by(id: @run.reload.arguments["backup"])
    return if made&.succeeded?

    made&.cancel
    folder = Backup::Folder.current.prepare
    arguments = { "token" => SecureRandom.hex(8), "why" => Backup::ASKED, "folder" => folder.to_s }
    backup = Current.set(run: @run) { Run.start_inside(@run, Backup::KIND, arguments:, prov: "declarado") }
    @run.update!(arguments: @run.arguments.merge("backup" => backup.id))
    backup.execute_now
    raise Run::Failure, I18n.t("brain2_switch.failures.copy") unless backup.reload.succeeded?
  rescue Backup::Refused, Brain::Error => refused
    raise Run::Failure, refused.message
  end

  # Everything that starts Brain 2 by itself, then its screen. What it finds is what is there now, so a second time ends what a first began.
  def stop
    in_words do
      folder = @run.arguments["folder"].to_s
      raise Brain2::Computer::Refused.new(:folder_gone) unless File.directory?(folder)

      found, aside = self.class.running(folder, computer: @computer), Brain2::Aside.open_for(folder)
      raise Brain2::Computer::Refused.new(:other_kept) unless aside.folder == folder

      found["services"].each { aside.take(it, @computer) }
      aside.take_lines(found["lines"], @computer)
      close_screens(folder)
      raise Brain2::Computer::Refused.new(:still_on) if self.class.running(folder, computer: @computer).values_at("services", "lines", "screens").any?(&:any?)

      aside.switched
      raise Run::Warning, I18n.t("brain2_switch.notes.wrote_after") unless Brain2::Import.asking { it.look(folder) }["fingerprint"] == @run.arguments["fingerprint"]
    end
  end

  # Before Brain 2 is on again: there are never two that work by themselves.
  def quiet
    raise Run::Skipped, I18n.t("brain2_switch.notes.quiet_already") unless turn_auto_sync_off
  end

  def put_back
    in_words do
      aside = Brain2::Aside.current
      raise Brain2::Computer::Refused.new(:copy_broken) if aside.nil? || aside.unread?
      raise Brain2::Computer::Refused.new(:folder_gone) unless File.directory?(aside.folder)
      next unless aside.open?

      # This step may be taken up days after the one before it, with Auto-sync on again.
      again = turn_auto_sync_off
      told = aside.put_back(@computer)
      aside.returned
      notes = told.filter_map { |key, names| I18n.t(key, scope: "brain2_switch.notes", names: names.to_sentence, count: names.size) if names.any? }
      notes.unshift(I18n.t("brain2_switch.notes.quiet_again")) if again
      raise Run::Warning, notes.join(" ") if notes.any?
    end
  end

  private
    # Those that are Brain 2's in a look of now: since the first one the routines were let go, and a number may be another program's.
    def close_screens(folder)
      now = @computer.reading
      screens = self.class.running(folder, computer: @computer, now:)["screens"]
      now[:processes].select { screens.include?(it["pid"]) }.each { @computer.close(it) }
    end

    # Whether it was on. A round that began before is waited for, and no other begins beside this job (AutoSync.busy).
    def turn_auto_sync_off
      AutoSync::Settings.current.enabled?.tap do |on|
        Preference.current.change_auto_sync(enabled: false, prov: "declarado", source: "painel") if on
        raise Run::Failure, I18n.t("brain2_switch.failures.round_here") if Run.at_work(AutoSync::KIND)
      end
    end

    def in_words
      yield
      nil
    rescue Brain2::Computer::Refused => refused
      raise Run::Failure, self.class.words(refused)
    rescue Harness::Refused => refused
      raise Run::Failure, I18n.t("brain2_switch.failures.file", name: File.basename(refused.path.to_s))
    rescue Brain::Extensions::Refused, Brain::Error => refused
      raise Run::Failure, refused.message
    end
end
