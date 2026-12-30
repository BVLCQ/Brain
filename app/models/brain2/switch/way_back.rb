# What "Voltar para o Brain 2" does, as he reads it before his yes. It needs no extension: what was kept says it all.
class Brain2::Switch::WayBack
  def initialize(aside)
    @aside = aside
  end

  def to_h = { "folder" => @aside.folder, "services" => @aside.services, "lines" => @aside.lines, "auto_sync" => auto_sync? }

  def lines
    [ (say(:auto_sync) if auto_sync?), *services, (say(:crontab, count: @aside.lines.size) if @aside.lines.any?), say(:screen), say(:stays), say(:not_there), say(:again) ].compact
  end

  private
    def auto_sync? = AutoSync::Settings.current.enabled?

    def services
      @aside.services.any? ? [ say(:services, count: @aside.services.size), say(:names, names: @aside.services).under ] : []
    end

    def say(key, **values) = Gate::Line.say("brain2_switch.way_back.#{key}", **values)
end
