# Which of the two is on, as the disk and this computer say it now, whatever a job came to: what the page says first (P9-03a). Nothing of
# this computer is read before a switch.
class Brain2::Switch::Standing
  STATES = %w[ unread returned returned_short alone again halfway unseen ].freeze

  attr_reader :aside

  def initialize(aside = Brain2::Aside.current, computer: Brain2::Computer.new)
    @aside, @computer = aside, computer
  end

  def open? = aside.present? && aside.open?
  def switched? = open? && aside.switched?
  # Whether "Voltar para o Brain 2" has something to do that can be read.
  def way_back? = aside.present? && !aside.unread? && (aside.open? || aside.keeps? || own_owed.any?)

  # nil while no switch began. `alone`: only this Brain works by itself. `again`: Brain 2 has something on after the switch. `halfway`: a
  # switch that did not end. `returned_short`: something that went back is gone or off since. `unseen`: nobody can tell now, as in a checkout,
  # which reads nothing of this computer.
  def state
    return if aside.nil?

    @state ||= if aside.unread? then "unread"
    elsif !aside.open? then { nil => "unseen", true => "returned" }.fetch(lost && lost.empty? && own_owed.empty?, "returned_short")
    elsif on.nil? then "unseen"
    elsif !aside.switched? then "halfway"
    else on.any? ? "again" : "alone"
    end
  end

  # What was taken and is still away, and what of Brain 2's is on: `services`, `lines` and `screens`, each with how many.
  def away = @away ||= look { counted("services" => aside.services_out(@computer).size, "lines" => aside.lines_out(@computer).size, "agents" => out.size, **aside.names_kept) } || {}

  # After the way back: what of it is not in its place, or was on and is not now. nil when nobody can tell.
  def lost
    return @lost if defined?(@lost)

    @lost = look { counted("services" => aside.services_off(@computer).size, "lines" => aside.lines_out(@computer).size, "agents" => out.size, **aside.names_kept) }
  end

  # The agents whose entry of Brain 2's a way back that ended did not put back, and why, as they are now.
  def owed = (look { out } if aside&.owes?).to_a

  def on
    return @on if defined?(@on)

    @on = look do
      found = Brain2::Switch.look_at(aside.folder, computer: @computer) if Brain2::Import.importer
      counted(found.slice("services", "lines", "screens").transform_values(&:size)) if found && !found["unsure"] && [ *found["unread"], *found["untold"] ].empty?
    end
  end

  # His agents as the switch would find them now, each that would change or is left as it is; none when nobody can tell (P9-03b).
  def agents = @agents ||= (look { Brain2::Agents.new(aside.folder, computer: @computer).outward if Brain2::Import.importer } if switched?).to_a
  def waiting = agents.select(&:act)
  def left = agents.select(&:left)

  # The app's name, its icon and the command, in the same way (P9-03c); and after a way back, what of them is still kept, and why.
  def names = @names ||= (look { Brain2::Names.new(aside.folder, computer: @computer, live: false).outward if Brain2::Import.importer } if switched?) || Brain2::Names::Found.new
  def names_owed = @names_owed ||= (look { Brain2::Names.new(aside.folder, computer: @computer, live: false).homeward(aside) } if aside&.owes?) || Brain2::Names::Found.new

  # What is so of this Brain's icon, once the app has the name: how he opens it, or what of it is still missing.
  def icon_words
    if names.icon.in?(%i[ rename make ]) then I18n.t(names.icon, scope: "configurations.import_switches.standing.icon")
    else Brain2::Names.note(names)
    end if aside&.names?
  end

  # Of this Brain's own things, those that a way back that ended could not take or rename, by why (`brain2_switch.names.left`): nothing of Brain 2's.
  def own_owed
    return [] unless aside&.owes_own?

    [ ({ rename: :icon_closed_back, drop: :icon_undropped, keep: :icon_keeps }[names_owed.icon]), (:command_undone if names_owed.command == :drop),
      *names_owed.left.map(&:first).select { it.in?(%i[ icon_closed_back icon_blocked_back ]) } ].compact.uniq
  end

  # Whether a part of the switch that came later, or one of his agents, still waits for his yes.
  def incomplete? = switched? && (!aside.agents? || waiting.any? || names.any?)

  # What he has to know of this Brain's memory, by Brain's own records (P9-03d); nil when it is as it should be.
  def memory = (@memory ||= Brain2::Switch::Remembering.new if switched?)&.then { it.standing }
  def memory_state = memory && @memory.state

  def auto_sync? = AutoSync::Settings.current.enabled?

  private
    # Of this computer only in an installed Brain, and nil when it does not say.
    def look
      yield if Brain2::Switch.available?
    rescue Brain2::Computer::Refused, Harness::Refused, Brain::Extensions::Refused, SystemCallError
      nil
    end

    def out = @out ||= Brain2::Agents.new(aside.folder, computer: @computer).out(aside)

    def counted(numbers) = numbers.reject { |_, count| count.zero? }
end
