# One agent of this computer, by the file its servers are in: its own, or the one of a config folder he gave it (P9-03b). `harness` is what connects
# it to this Brain; for one that is not connected, or that an older database restored does not know, it is what Conectar would save, which reads the
# same token file, so this Brain's own entry is known all the same. It judges a text of that file, and writes nothing.
class Brain2::Agents::Place
  OLD, NEW = Brain::ServerName::NAMES

  attr_reader :harness

  def initialize(kind, config_dir, harness = nil)
    @agent, @config_dir = Harness::Agent.fetch(kind), config_dir
    @harness = harness || Harness.new(slug: kind, name: @agent.name, agent_kind: kind, config_dir:)
  end

  def known? = harness.persisted?

  def to_h = { "kind" => @agent.kind, "config_dir" => @config_dir }
  def name = @config_dir.empty? ? @agent.name : I18n.t("brain2_switch.agents.apart", agent: @agent.name)
  def path = @agent.registration_path(home:, config_dir: @config_dir)
  def registration = @agent.registration(home:, config_dir: @config_dir)

  # An agent that left this computer never gets its folder made again (Harness::Connectable#refuse_when_gone).
  def there? = @agent.detected?(home:, path: Harness.machine.path) && (@config_dir.empty? || File.directory?(@config_dir))

  # What the switch does here: one of Brain2::Agents::ACTS, why it is left, or nil for nothing. The block says whether an entry is this Brain 2's.
  def outward(text, format)
    entry = format.entry(text, NEW)

    if of_another?(text, format, OLD, NEW) then (:another if known? || (entry && yield(entry)))
    elsif ours(text, format, NEW).in?(%i[ present changed ]) then left_behind(OLD)
    elsif entry && !yield(entry) then :taken
    else
      case ours(text, format, OLD)
      when :present then harness.skill_moves?(from: OLD, to: NEW) ? (entry ? :both : :rename) : :skill_changed
      when :changed then :changed
      when :foreign then harness.connected? ? :changed : (:take if entry)
      else :take if entry
      end
    end
  end

  # And the way back. `kept` is what the journal has of it: with an `entry` when Brain 2's was taken from here. The block says the same, so one that
  # he put back himself is back.
  def homeward(text, format, kept)
    entry, here = kept&.fetch("entry", nil), format.entry(text, NEW)
    return (:another if known? || kept) if of_another?(text, format, NEW) # with its entry under the other name, the place of Brain 2's is free

    case ours(text, format, NEW)
    when :changed then :changed
    when :present
      if format.entry(text, OLD) then :old_taken
      elsif !harness.skill_moves?(from: NEW, to: OLD) then :skill_changed
      else entry ? :both : :rename
      end
    else
      if kept && entry.nil? && here then :changed
      elsif entry.nil? || (here && (same?(text, format, entry) || yield(here))) then (left_behind(NEW) if known? || kept)
      else here ? :occupied : :give
      end
    end
  end

  private
    def home = Harness.machine.home
    def ours(text, format, name) = harness.state_in(text, format, name)

    # Whether the entry of a Brain 3 under one of these names is another's of this computer, or cannot be proved to be this one's: every Brain names
    # the same token file, so the entry alone does not say (Harness::Connectable#taken_by_another?). A token or a mark that does not read proves nothing.
    def of_another?(text, format, *names)
      names.any? { ours(text, format, it).in?(%i[ present changed ]) } && harness.taken_by_another?
    rescue Harness::Refused
      true
    end

    def left_behind(name) = (:skill if harness.skill_waits?(name))
    def same?(text, format, entry) = format.lift(text, NEW).last.except("at", "left") == entry.except("at", "left")
end
