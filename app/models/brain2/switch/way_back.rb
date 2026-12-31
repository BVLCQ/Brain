# What "Voltar para o Brain 2" does, as he reads it before his yes. It needs no extension: what was kept says it all. Once the way back ended, it is only
# about the agents whose entry is still kept: the routines, the crontab and this Brain's Auto-sync stay as he has them.
class Brain2::Switch::WayBack
  def initialize(aside, agents, names, memory)
    @aside, @agents, @names, @memory = aside, agents, names, memory
  end

  def to_h = { "folder" => @aside.folder, "services" => services, "lines" => crontab, "auto_sync" => auto_sync?,
    "agents" => @agents.map { [ it.place.path, it.act, it.left ] }, "names" => @names.to_h, "memory" => (goes_on if @aside.open?) }

  def lines
    if @aside.open?
      [ (say(:auto_sync) if auto_sync?), *(named(:services, services) if services.any?), (say(:crontab, count: crontab.size) if crontab.any?), *agents, *names, say(:screen), say(:stays), *memory, say(:not_there), say(:again) ].compact
    else [ say(:rest), *agents, *names ]
    end
  end

  private
    def auto_sync? = @aside.open? && AutoSync::Settings.current.enabled?
    def services = @aside.open? ? @aside.services : []
    def crontab = @aside.open? ? @aside.lines : []

    def agents
      going, giving = @agents.select(&:renames?), @agents.select { it.act.in?(%i[ both give ]) }
      [ *named(:agents_go, names_of(going)), *named(:agents_give, names_of(giving)), *@agents.select(&:left).map { left_line(it) },
        *Brain2::Agents.ways(@agents.reject { @aside.keeps_of?(it.place.path) }).map { Gate::Line.say(it) },
        (say(:agents_permissions) if going.any?), (say(:agents_open) if @agents.any?(&:act)) ].compact
    end

    def names
      [ (say(:app_name) if @names.app), *named(:icons_give, @names.names), (say("icon.#{@names.icon}") if @names.icon), (say("command.#{@names.command}") if @names.command),
        *@names.left.map { |reason, name| Gate::Line.say("brain2_switch.names.left.#{reason}", **{ name: }.compact) } ].compact
    end

    # This Brain's memory stays with the rest of what is here; what goes on in it is said, and what the LLM goes on reading, and charging for.
    def memory = [ say(:memory), *goes_on.map { say(it) } ]

    def goes_on
      [ (:memory_rebuilding if @memory.state == :rebuilding), (:memory_read if @memory.read_on?), (:memory_unseen if @memory.state == :unseen) ].compact
    end

    def left_line(finding)
      agent, why, todo = finding.place.name, *%w[ why todo ].map { Gate::Line.say("brain2_switch.agents.#{it}.#{finding.left}") }
      @aside.keeps_of?(finding.place.path) ? say(:agents_kept, agent:, why:, todo:) : say(:agents_left, agent:, why:)
    end

    def names_of(findings) = findings.map { it.place.name }

    def named(key, names)
      names.any? ? [ say(key, count: names.size), say(:names, names:).under ] : []
    end

    def say(key, **values) = Gate::Line.say("brain2_switch.way_back.#{key}", **values)
end
