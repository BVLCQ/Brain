# "Usar o Brain 3" and "Voltar para o Brain 2" (C-07, N-08, P9-03a; spec/09 §4, ADR-0036; the owner's pick A of `imp-troca`): two live
# jobs, one the other's way back. The switch copies this Brain, sets aside what starts Brain 2 by itself, closes its screen and gives this Brain
# the name `brain` in his agents (Brain2::Agents, P9-03b), and asks this Brain's memory for what it still lacks (Remembering, P9-03d); the way back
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
        Plan.new(folder:, now:, wrote: now["fingerprint"] != origin["fingerprint"], running: running(folder), agents: Brain2::Agents.new(folder).outward, names: Brain2::Names.new(folder).outward,
          memory: Remembering.new.state, switched: Brain2::Aside.current&.switched?)
      end
    rescue Brain2::Computer::Refused => refused
      refuse refused
    end

    # While something is kept: all of it, or, once the way back ended, the entries of the agents it could not give back, and those alone.
    def way_back
      refuse :not_installed unless available?

      aside = Brain2::Aside.current
      refuse :nothing_kept unless aside&.way_back?
      refuse :kept_unread if aside.unread?
      refuse :folder_gone unless File.directory?(aside.folder)

      WayBack.new(aside, Brain2::Agents.new(aside.folder).homeward(aside), Brain2::Names.new(aside.folder).homeward(aside), Remembering.new)
    end

    def start(plan) = launch(KIND, "folder" => plan.folder, "fingerprint" => plan.fingerprint, "agents" => plan.agent_files, "names" => plan.names_found)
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

    # Conectar and the like write in the same files; they wait for this too (Harness::Connectable#busy).
    def busy(but: nil)
      Brain2::Import.busy(but:) || (I18n.t("brain2_switch.refusals.connecting") if Run.at_work(Harness::Connectable::RUN_KINDS))
    end

    def at_work?(but: nil) = Run.at_work(KINDS, but:).present?
    def last_run = Run.includes(:steps).where(kind: KINDS).order(id: :desc).first

    def define
      Run.define KIND, as: :owner_act, in_person: true, alone: ->(_arguments, but) { Brain2::Switch.busy(but:) } do
        step(:copy, idempotent: true) { |run| Brain2::Switch.new(run).copy }
        step(:stop, idempotent: true) { |run| Brain2::Switch.new(run).stop }
        step(:agents, idempotent: true) { |run| Brain2::Switch.new(run).pass_agents }
        step(:names, idempotent: true) { |run| Brain2::Switch.new(run).pass_names }
        step(:memory, idempotent: true) { Brain2::Switch::Remembering.new.ask }
        step(:record, idempotent: true) { |run| Brain2::Switch.new(run).record_switch }
      end
      Run.define BACK, as: :owner_act, in_person: true, alone: ->(_arguments, but) { Brain2::Switch.busy(but:) } do
        step(:quiet, idempotent: true) { |run| Brain2::Switch.new(run).quiet }
        step(:put_back, idempotent: true) { |run| Brain2::Switch.new(run).put_back }
        step(:agents, idempotent: true) { |run| Brain2::Switch.new(run).return_agents }
        step(:names, idempotent: true) { |run| Brain2::Switch.new(run).return_names }
        step(:record, idempotent: true) { |run| Brain2::Switch.new(run).record_return }
      end
    end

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

  # What the switch changed, for the History: how many, and no name.
  def record_switch
    Brain2::Aside.current.then { @run.record_brain2_set_aside(services: it.services.size, lines: it.lines.size, agents: it.changed_agents.size, icons: it.icons.size) }
  end

  # Before Brain 2 is on again: there are never two that work by themselves. Where it is back already, what he chose since stays.
  def quiet
    raise Run::Skipped, I18n.t("brain2_switch.notes.back_already") unless Brain2::Aside.current&.open?
    raise Run::Skipped, I18n.t("brain2_switch.notes.quiet_already") unless turn_auto_sync_off
  end

  def put_back
    in_words do
      aside = journal
      raise Brain2::Computer::Refused.new(:folder_gone) unless File.directory?(aside.folder)
      raise Run::Skipped, I18n.t("brain2_switch.notes.back_already") unless aside.open?

      # This step may be taken up days after the one before it, with Auto-sync on again.
      again = turn_auto_sync_off
      told = aside.put_back(@computer)
      notes = told.filter_map { |key, names| I18n.t(key, scope: "brain2_switch.notes", names: names.to_sentence, count: names.size) if names.any? }
      notes.unshift(I18n.t("brain2_switch.notes.quiet_again")) if again
      raise Run::Warning, notes.join(" ") if notes.any?
    end
  end

  # His agents, once Brain 2 is stopped: only those he read of. One that was left does not hold the others, and the page goes on saying it.
  def pass_agents
    in_words do
      aside = journal
      left = Brain2::Agents.new(aside.folder, computer: @computer).pass(aside, named: @run.arguments["agents"].to_a)
      aside.agents_passed
      raise Run::Warning, told_of(left) if left.any?
    end
  end

  # One the switch changed and whose file cannot be read or written now stops the job, to be tried again, with everything else already back. That may
  # be days later, with Auto-sync on again, so it goes off here too. One left for any other reason holds nothing: its entry stays kept, and a way back
  # of its own gives it back once he mended it.
  def return_agents
    in_words do
      aside = journal
      again = turn_auto_sync_off if aside.open?
      aside.agents_returning
      left = Brain2::Agents.new(aside.folder, computer: @computer).give_back(aside)
      stuck = left.select { it.left.in?(%i[ unread skill_stays ]) && aside.agent(it.place.path) }
      raise Run::Failure, told_of(stuck, aside) if stuck.any?

      notes = [ (I18n.t("brain2_switch.notes.quiet_again") if again), told_of(left, aside).presence ].compact
      raise Run::Warning, notes.join(" ") if notes.any?
    end
  end

  # The name last, once nobody else answers by it: Brain 2's icon and command aside, then the app, its icon and `brain`. Answers what is so of its icon when
  # it is not that it took the name.
  def pass_names
    said = nil
    in_words do
      aside = journal
      names = Brain2::Names.new(aside.folder, computer: @computer)
      made = aside.own_icon == "made"
      left = names.pass(aside, read_of: @run.arguments["names"].to_h)
      said = aside.own_icon == "made" && !made ? I18n.t("brain2_switch.names.icon.made") : (Brain2::Names.note(names.outward) unless left.include?([ :icon_clicks, nil ]))
      raise Run::Warning, [ names_told(left), said ].compact.join(" ") if left.any?
    end
    said
  end

  # As the agents' step, it may be taken up days later, so Auto-sync goes off here too. Nothing of a name holds the way back: what did not go back stays kept.
  def return_names
    in_words do
      aside = journal
      again = turn_auto_sync_off if aside.open?
      left = Brain2::Names.new(aside.folder, computer: @computer).give_back(aside)
      notes = [ (I18n.t("brain2_switch.notes.quiet_again") if again), names_told(left).presence ].compact
      raise Run::Warning, notes.join(" ") if notes.any?
    end
  end

  # The journal is closed only here, once everything was gone through, and what it still has is what an agent's own file, read again, does not. The
  # History comes first: it tells of what the journal is about to let go.
  def record_return
    in_words do
      aside = journal
      out = Brain2::Agents.new(aside.folder, computer: @computer).out(aside).map { it.place.path }
      services, lines = aside.open? ? [ aside.services.size, aside.lines.size ] : [ 0, 0 ]
      short = out.any? || aside.names_kept.any? || !aside.own_icon.nil? || aside.made_command?
      outcome = if aside.open? then ("short" if short) else short ? "rest_short" : "rest" end
      @run.record_brain2_put_back(services:, lines:, agents: aside.agents.size - out.size, **{ outcome: }.compact)
      aside.returned(out)
    end
  end

  private
    def journal
      Brain2::Aside.current.tap { raise Brain2::Computer::Refused.new(:copy_broken) if it.nil? || it.unread? }
    end

    def names_told(left) = left.map { |reason, name| Brain2::Names.words(reason, name) }.join(" ")

    # On the way back, one whose skill alone stayed has Brain 2's entry in its file already.
    def told_of(left, aside = nil)
      kept, others = left.partition { it.left != :skill_stays && aside&.keeps_of?(it.place.path) }
      said = others.map { I18n.t("brain2_switch.agents.left", agent: it.place.name, why: I18n.t(it.left, scope: "brain2_switch.agents.why")) }
      [ *said, *Brain2::Agents.ways(others).map { I18n.t(it) }, *kept.map(&:kept_words), (I18n.t("brain2_switch.agents.mend") if kept.any?) ].compact.join(" ")
    end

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
