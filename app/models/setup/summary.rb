# Pronto (B-13, P-20, U9): what his choices left, a row per step, each read now from the records the step writes and never from
# what the setup showed him: a step undone since, an agent he disconnected, an extension that went off or a server that stopped
# is told as it is. What nobody tried is said to be untried, never to work.
class Setup::Summary
  # `state` is a key of `setup.card`: `settled`, `skipped`, `missing`, `under_way`, `attention` or `nothing`, for a step that asks
  # nothing of him. `facts` are sentences; `needs` are what waits for him, beside the step itself.
  Row = Data.define(:step, :state, :facts, :needs, :task) do
    def pending? = state.in?(%i[ skipped missing under_way ]) || needs.any?
  end

  # What waits for him, with the page that shows it: the step, unless what he needs to see is elsewhere.
  Need = Data.define(:text, :path)

  # The names a row lists before it counts the rest.
  NAMES_MAX = 6

  def initialize(setup)
    @setup = setup
    @runs = []
  end

  # What this page is about is every step but the first, a choice already made, and this one.
  def rows
    @rows ||= @setup.lines.reject { it.step.key.in?(%w[ inicio pronto ]) }.map { row(it) }
  end

  def pending = rows.select(&:pending?)

  # The tasks that skipping left for a step that is not there now, its extension off: he may close them, or turn it on again.
  def left_over
    @left_over ||= Setup::Skip.tasks(Setup::CORE - @setup.steps).values
  end

  def pending_count = pending.size + left_over.size

  # The jobs at work that the rows speak of, which the page follows.
  def following
    rows
    @runs.uniq
  end

  # What becomes of what he brings to Documentos: a key of `setup.summary.first.documents`.
  def reader
    if AutoSync.agent.nil? then :nobody
    elsif auto_sync_times.in?(%i[ times shift ]) then :rounds
    else :asked
    end
  end

  # [ open, all ] of the doors, which start closed and no step opens.
  def doors
    @doors ||= DoorSetting.listed.then { |doors| [ doors.count(&:open?), doors.size ] }
  end

  private
    def row(line)
      facts, needs, working = line.step.entry ? [ [ line.step.summary ] ] : send(line.step.key)
      needs = needs.to_a.compact.map { |text, path| Need.new(text:, path: path || line.step.path) }
      Row.new(step: line.step, state: state_of(line, needs, working), facts: facts.compact, needs:, task: line.task)
    end

    def state_of(line, needs, working)
      if line.task then :skipped
      elsif needs.any? then :attention
      elsif working || line.standing == :under_way then :under_way
      elsif !line.asks then :nothing
      else line.standing
      end
    end

    # Each step answers its facts, what waits for him (a sentence, or one with the page it leads to), and whether a job of its is
    # at work.

    def voce
      owner, shifts = Person.find_by(owner: true), Shift.count
      who = [ profile&.name || owner.name, profile&.role.presence ].compact.join(" · ") if owner
      [ [ who ? "#{who}." : say("voce.nobody"), say("voce.shifts", count: shifts) ] ]
    end

    def sobre
      draft, given = Setup::Draft.last, Setup::Answers.originals.count
      about = profile&.about.present?
      facts = [ say(about ? "sobre.written" : "sobre.blank"), (say("sobre.given", count: given) if given.positive?) ]
      [ facts, [ (say("sobre.proposal") if profile&.proposal), (say("sobre.stopped") if stopped?(draft) && !about && !profile&.proposal) ], working?(draft) ]
    end

    def agente
      entries = Harness::Roster.new.entries
      facts = entries.select(&:connected?).map { it.tested_at ? say("agente.answered", agent: it.name, at: day(it.tested_at)) : say("agente.untried", agent: it.name) }
      facts += tokens
      needs = entries.filter_map { [ say("agente.#{it.state}", agent: it.name), "#{Setup::Step::PATH}agente?agente=#{it.kind}" ] if it.state.in?(%i[ failed leftover ]) }
      [ facts.presence || [ say("agente.none") ], needs, entries.select(&:busy?).map { working?(it.run) }.any? ]
    end

    # One Brain does not connect by itself: only the token's use says that it got here.
    def tokens
      used = AccessToken.active.for_other_agent.pluck(:last_used_at)
      return [] if used.empty?

      [ (last = used.compact.max) ? say("agente.token_used", at: day(last)) : say("agente.token") ]
    end

    def extensoes
      on, off = Brain::Extensions.registry.manifests.partition { extensions_on.include?(it.name) }
      off = off.reject { Setup::ExtensionChoices::ELSEWHERE.include?(it.category) }
      [ [ on.any? ? say("extensoes.on", titles: titles(on)) : say("extensoes.none"), (say("extensoes.off", titles: titles(off)) if off.any?) ] ]
    end

    def conectores
      choices = Setup::SourceChoices.new
      listed, stopped = choices.cards.flat_map(&:listed), choices.stopped(choices.off.values.flatten)
      sources = listed.grep(Source)
      read = sources.select(&:read?)
      none, sources_page = Source.all.any?(&:read?) ? "none_here" : "none", Rails.application.routes.url_helpers.settings_sources_path
      facts = [
        (listed.any? ? say("conectores.listed", names: some(listed.map { it.is_a?(Source) ? it.key : it.name }), count: listed.size) : say("conectores.#{none}")),
        (say("conectores.nobody") if read.any? && choices.agents.empty?),
        (say("conectores.unread") if read.any? && choices.agents.any? && read.none?(&:last_pulled_at)),
        (say("conectores.switched_off", count: sources.count { !it.enabled }) if sources.any? { !it.enabled })
      ]
      [ facts, [
        ([ say("conectores.toolless", names: some(sources.select(&:toolless?).map(&:key))), sources_page ] if sources.any?(&:toolless?)),
        ([ say("conectores.failing", names: some(sources.select(&:failing?).map(&:key))), sources_page ] if sources.any?(&:failing?)),
        (say("conectores.stopped", count: stopped.size) if stopped.any?)
      ] ]
    end

    def memoria
      memory = @setup.memory
      standing, leaving = memory.standing, memory.leaving
      working?(memory.run)
      facts = [ (say("memoria.mode", mode: I18n.t(memory.setup.mode, scope: "settings.memory.modes")) if memory.chosen? && !memory.off?), say("memoria.#{standing}"),
        (say(standing == :working ? "memoria.leaves" : "memoria.will_leave", names: leaving.names) if memory.chosen? && leaving.any?), leaving.server ]
      [ facts, [ (say("memoria.look") if standing.in?(%i[ interrupted failed canceled down unsupported ])) ], standing == :under_way ]
    end

    def maquina
      check = Setup::MachineCheck.last
      looked = say("maquina.found", at: day(check.finished_at)) if check&.succeeded? && check.steps.any?(&:warned?)
      times = auto_sync_times
      [ [ say("maquina.auto_sync.#{times}", times: auto_sync.times.to_sentence), login_words, looked ],
        [ (say("maquina.no_time") if times == :never), (I18n.t("setup.machine.login.still_on") if login_start&.changeable? && login_start.refused_off?) ], working?(check) ]
    end

    # Whether Brain is installed as an app the browser alone knows (ADR-0031 item 12).
    def app
      [ [ say("app") ] ]
    end

    def planejamento
      asked, draft = Setup::PlanDraft.last, Setup::PlanDraft.current
      counts = { goals: Goal, projects: Project, deliverables: Deliverable }.transform_values(&:count).select { |_level, count| count.positive? }
      planned = counts.map { |level, count| I18n.t(level, scope: "setup.trees.counts", count:) }.to_sentence
      waiting = draft&.standing&.waiting?
      [ [ counts.any? ? "#{planned}." : say("planejamento.none") ], [ (say("planejamento.draft") if waiting), (say("planejamento.stopped") if stopped?(asked&.run) && !waiting && counts.empty?) ], working?(asked&.run) ]
    end

    # Whether a job is at work, and then the page follows it.
    def working?(run)
      run.present? && run.active? && !run.interrupted? && @runs.push(run).any?
    end

    def stopped?(run) = run.present? && (run.failed? || run.interrupted?)

    def auto_sync = @auto_sync ||= AutoSync::Settings.current

    # When Auto-sync runs: `off`, at `times` of his, before the first shift of the day (`shift`), or `never`, on with neither.
    def auto_sync_times
      if !auto_sync.enabled? then :off
      elsif auto_sync.times.any? then :times
      elsif Shift.exists? then :shift
      else :never
      end
    end

    def login_start = @login_start ||= Health::Checks.machine.login_start

    # What the next login does here, or why no login opens this Brain, in A máquina's own words.
    def login_words
      elsewhere = login_start ? login_start.elsewhere : :none

      if elsewhere then I18n.t(elsewhere, scope: "setup.machine.login.elsewhere")
      elsif !login_start.on? then say("maquina.by_icon")
      else say(Health::Checks.machine.system_name == "wsl" ? "maquina.with_wsl" : "maquina.with_system")
      end
    end

    def profile = @profile ||= Profile.order(:id).first
    def extensions_on = @extensions_on ||= Extension.on.pluck(:name)
    def titles(manifests) = manifests.map { it.title || it.name }.sort_by { Folding.fold(it) }.to_sentence

    def some(names)
      rest = names.size - NAMES_MAX
      rest.positive? ? say("more", names: names.first(NAMES_MAX).join(", "), count: rest) : names.to_sentence
    end

    def day(time) = time.in_time_zone(Current.zone).strftime("%d/%m/%Y")
    def say(key, **) = I18n.t("setup.summary.rows.#{key}", **)
end
