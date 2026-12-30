# What "Voltar para o Brain 2" does, as he reads it before his yes. It needs no extension: what was kept says it all.
class Brain2::Switch::WayBack
  def initialize(aside, agents)
    @aside, @agents = aside, agents
  end

  def to_h = { "folder" => @aside.folder, "services" => @aside.services, "lines" => @aside.lines, "auto_sync" => auto_sync?,
    "agents" => @agents.map { [ it.place.path, it.act, it.left ] } }

  def lines
    [ (say(:auto_sync) if auto_sync?), *services, (say(:crontab, count: @aside.lines.size) if @aside.lines.any?), *agents, say(:screen), say(:stays), say(:not_there), say(:again) ].compact
  end

  private
    def auto_sync? = AutoSync::Settings.current.enabled?

    def services
      @aside.services.any? ? [ say(:services, count: @aside.services.size), say(:names, names: @aside.services).under ] : []
    end

    def agents
      going, giving = @agents.select(&:renames?), @agents.select { it.act.in?(%i[ both give ]) }
      [ *named(:agents_go, going), *named(:agents_give, giving), *@agents.select(&:left).map { say(:agents_left, agent: it.place.name, why: Gate::Line.say("brain2_switch.agents.why.#{it.left}")) },
        (say(:agents_open) if @agents.any?(&:act)) ].compact
    end

    def named(key, findings)
      findings.any? ? [ say(key, count: findings.size), say(:names, names: findings.map { it.place.name }).under ] : []
    end

    def say(key, **values) = Gate::Line.say("brain2_switch.way_back.#{key}", **values)
end
