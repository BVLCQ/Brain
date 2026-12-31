# What the switch does, as he reads it before his yes, and what the ticket binds: Brain 2 as it was looked at, so what changed since asks again.
class Brain2::Switch::Plan
  attr_reader :folder

  def initialize(folder:, now:, wrote:, running:, agents:, names:, memory:, switched:)
    @folder, @now, @wrote, @running, @agents, @names, @memory, @switched = folder, now, wrote, running, agents, names, memory, switched
  end

  # Whether Brain 2 is stopped already, and only the part that came later, or an agent, is missing.
  def completes? = @switched && nothing_on?

  # Whether something was written in Brain 2 since the import: none of it is here.
  def wrote? = @wrote
  def fingerprint = @now["fingerprint"]
  def to_h = { "folder" => folder, "fingerprint" => fingerprint, "wrote" => wrote?, "auto_sync" => auto_sync?, "running" => @running, "agents" => @agents.map { [ it.place.path, it.act, it.left ] }, "names" => @names.to_h, "memory" => @memory }

  # What an agent may do from here on without asking him again, over everything else.
  def warning = (say(:agents_permissions) if @agents.any?(&:renames?))

  # The files of the agents he is told will change.
  def agent_files = @agents.select(&:act).map { it.place.path }
  def names_found = { "icons" => @names.icons, "app" => @names.app, "icon" => @names.icon&.to_s, "command" => @names.command&.to_s }

  def lines
    [ (say(:wrote) if wrote?), say(:copy), *stops, *stays, say(auto_sync? ? :auto_sync_on : :auto_sync_off), *agents, *names, *memory, say(:intact), say(:way_back) ].compact
  end

  private
    def auto_sync? = AutoSync::Settings.current.enabled?

    def nothing_on? = @running.values_at("services", "lines", "screens").all?(&:empty?)

    def stops
      return [ say(:nothing_on) ] if nothing_on?

      [ *named(:services, @running["services"]), (say(:crontab, count: @running["lines"].size) if @running["lines"].any?), (say(:screen) if @running["screens"].any?) ]
    end

    # What names Brain 2 and is not taken: his own, and another Brain 2's.
    def stays
      [ *named(:mentions, @running["mentions"]), *named(:cites, @running["cites"]), (say(:others, count: @running["others"]) if @running["others"].positive?) ]
    end

    # Each agent by name: the ones that go, those Brain 2's entry leaves, which of these are left with no Brain, and why one stays as it is.
    def agents
      going, taking = @agents.select(&:renames?), @agents.select(&:takes?)
      [ *named(:agents_go, names_of(going)), *named(:agents_take, names_of(taking)), *named(taking.one? ? :agents_alone_only : :agents_alone, names_of(taking - going)),
        *@agents.select(&:left).map { say(:agents_left, agent: it.place.name, why: Gate::Line.say("brain2_switch.agents.why.#{it.left}")) },
        *Brain2::Agents.ways(@agents).map { Gate::Line.say(it) },
        *(@agents.any?(&:act) ? [ say(:agents_open) ] : [ say(:agents_none) ]) ]
    end

    def names
      told = @names.left.any? { |reason, _| reason.in?(%i[ icon_held not_ours ]) }
      [ (say(@names.app ? :app_name : :app_name_stays) unless told), *named(:icons_take, @names.names), own_icon, (say("command.#{@names.command}") if @names.command),
        *@names.left.map { |reason, name| Gate::Line.say("brain2_switch.names.left.#{reason}", **{ name: }.compact) }, *([ say(:app_window), say(:app_pinned) ] if @names.app) ].compact
    end

    # This Brain's own, as it is there: what becomes of it, or how he opens this Brain without it.
    def own_icon
      case @names.icon
      when :rename, :make then say("icon.#{@names.icon}", name: @names.called)
      when nil then nil
      else Gate::Line.say("brain2_switch.names.icon.#{@names.icon}", **{ name: @names.called }.compact) if @names.app || @names.icons.any?
      end
    end

    # Of this Brain's memory, that the switch is no yes to what the LLM costs; and Brain 2's stays as it is.
    def memory = [ Gate::Line.say("brain2_switch.memory.gate.#{@memory}"), say(:memory) ]

    def names_of(findings) = findings.map { it.place.name }

    def named(key, names)
      names.any? ? [ say(key, count: names.size), say(:names, names:).under ] : []
    end

    def say(key, **values) = Gate::Line.say("brain2_switch.plan.#{key}", **values)
end
