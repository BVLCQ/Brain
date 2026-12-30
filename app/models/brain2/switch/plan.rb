# What the switch does, as he reads it before his yes, and what the ticket binds: Brain 2 as it was looked at, so what changed since asks again.
class Brain2::Switch::Plan
  attr_reader :folder

  def initialize(folder:, now:, wrote:, running:)
    @folder, @now, @wrote, @running = folder, now, wrote, running
  end

  # Whether something was written in Brain 2 since the import: none of it is here.
  def wrote? = @wrote
  def fingerprint = @now["fingerprint"]
  def to_h = { "folder" => folder, "fingerprint" => fingerprint, "wrote" => wrote?, "auto_sync" => auto_sync?, "running" => @running }

  def lines
    [ (say(:wrote) if wrote?), say(:copy), *stops, *stays, say(auto_sync? ? :auto_sync_on : :auto_sync_off), say(:agents), say(:memory), say(:intact), say(:way_back) ].compact
  end

  private
    def auto_sync? = AutoSync::Settings.current.enabled?

    def stops
      return [ say(:nothing_on) ] if @running.values_at("services", "lines", "screens").all?(&:empty?)

      [ *named(:services, @running["services"]), (say(:crontab, count: @running["lines"].size) if @running["lines"].any?), (say(:screen) if @running["screens"].any?) ]
    end

    # What names Brain 2 and is not taken: his own, and another Brain 2's.
    def stays
      [ *named(:mentions, @running["mentions"]), *named(:cites, @running["cites"]), (say(:others, count: @running["others"]) if @running["others"].positive?) ]
    end

    def named(key, names)
      names.any? ? [ say(key, count: names.size), say(:names, names:).under ] : []
    end

    def say(key, **values) = Gate::Line.say("brain2_switch.plan.#{key}", **values)
end
