# What is open after two Brains switch, worked out from both (rule B, ADR-0025 item 25):
# - off in the Brain that leaves: off, whatever the one that comes says;
# - on in both: on, with the settings of the one that leaves;
# - on in the one that leaves and off in the one that comes: off, and he is told.
#
# An agent's access is the agent's, however many tokens it has had: it is on while one works, and one works after when both know it.
#
# On the way back the Brain that comes is his own, kept as it was: only what changed since the restore went live counts, so with
# nothing changed it comes back exactly as it was. What changed is what differs from the marks the restore left (Closing), so
# what the restore itself wrote is never taken for his word.
#
# An import is his yes to what comes with it (P9-01c): the extensions that hold what it brought stay on, whatever they were here. Its
# sources read what Brain 2 read, never what the ones of the same name read here: each comes as it was there, but stays off when this
# Brain has it off, or on for something else, which is no reading he said yes to. Auto-sync's times are the import's, as he is told.
class Backup::Restore::Openings
  # No switch, only settings: they are always today's.
  ALWAYS = %w[ backup_settings memory_setup agent_limits ].freeze
  # Those of one row, which the Brain that comes may never have set.
  SET_ONCE = [ *ALWAYS, "auto_sync" ].freeze

  # `leaving` is nil for a Brain nobody can read any more: nothing is known to be on in it, so nothing is.
  # `brought` are the packages the Brain he goes by did not have (Packages): their extensions were not running in it, whatever its rows say.
  def initialize(arriving, leaving, back:, brought: [], imported: false)
    @arriving, @leaving, @back, @brought, @imported = arriving, leaving, back, brought.map { "extension:#{it}" }, imported
  end

  # Each opening of the one that comes, as it is to be.
  def rows
    @rows ||= (@arriving.openings.keys | (SET_ONCE & said.keys)).to_h do |key|
      row, today = @arriving.openings[key].to_h, said[key]
      after = { **row, **(imported_source?(key) ? {} : today.to_h), "on" => ALWAYS.include?(key) || !!(row["on"] && goes_on?(key, row, today)) }
      after.merge!("tokens" => both = Array(row["tokens"]) & Array(today.to_h["tokens"]), "on" => both.any?) if agent?(key)
      # With nobody to say what he lets an agent bring today, what the copy turned on is not taken for it.
      after["choices"] = row["choices"].to_h.reject { |_, on| on } if key == "agent_limits" && today.nil?
      # With no Brain here to say that his memory is in another server, a copy never starts sending there (P5-14, P-25).
      after = MemorySetup.at_home(after) if key == "memory_setup" && today.nil?
      # With the extension not here today, no key of it is either, and none comes back.
      after["keys"] = {} if key.start_with?("network:") && today.nil?
      after["on"] &&= held?(key)
      [ key, after ]
    end
  end

  def to_write = rows.reject { |key, row| row == @arriving.openings[key] }

  # What changed in the Brain that leaves since a restore put it in place, with what the ones before it had changed: later restores
  # carry it, so the way back to any kept Brain knows it.
  def words
    return {} unless (closing = @leaving&.last_closing)

    now, left = @leaving.openings, closing["left"]
    closing["words"].merge((left.keys | now.keys).reject { Backup::Restore::Side.marks_of(now[it]).include?(left[it]) }.index_with { now[it] })
  end

  # What he is told, by key. Off now and after; on now, off after; off now, on after; on, not as it was in the one that comes.
  def stays_off = named(@arriving.openings.keys.select { on?(@arriving.openings, it) && !on?(rows, it) && !on?(live, it) })
  def goes_off = named(live.keys.select { on?(live, it) && !on?(rows, it) && !agent?(it) }).except(*sources_apart.keys, *only_here.keys)
  # Agents whose access of today does not work after, which may have had another one there; and those of whose tokens some do
  # and some do not, two terminals of one name.
  def reconnect = named(cut_off.reject { on?(rows, it) })
  def reconnect_some = named(cut_off.select { on?(rows, it) })
  def comes_on = named(rows.keys.select { on?(rows, it) && !on?(live, it) && !ALWAYS.include?(it) })
  def kept = named(to_write.keys.select { on?(rows, it) && !agent?(it) })

  # Of an import's sources: those that come on, and those on in both that read another thing in each.
  def sources_on = named(rows.keys.select { imported_source?(it) && on?(rows, it) })
  def sources_apart = named(rows.keys.select { imported_source?(it) && on?(@arriving.openings, it) && on?(live, it) && !on?(rows, it) })
  # And the sources and the repositories the import does not have, on here or off: there is no switch of them there to turn on again.
  def only_here = @imported ? named(live.keys.select { it.start_with?("source:", "repository:") } - rows.keys) : {}

  # The agents whose permissions nobody can tell, as their file is closed to Brain: they are in none of the lists.
  def unread_rules = [ rows, live ].flat_map(&:keys).uniq.select { unread?(it) }.map { name_of(it) }.uniq

  # A yes to a door's payload opens nothing by itself, and is not named to him.
  def named(keys) = keys.reject { it.start_with?("approval:") || unread?(it) }.index_with { name_of(it) }

  def kept_keys? = live.key?("memory_setup")

  # Off sources that only one of the two has: no switch of them changes, and the list does.
  def sources_differ?
    ((live.keys | rows.keys) - (live.keys & rows.keys)).any? { it.start_with?("source:") && !on?(live, it) && !on?(@arriving.openings, it) }
  end

  # Each in his words, once: what somebody named is a value of the line (Gate::Line). The way back is on the page that says them, so
  # one that no words here know, of an extension that is gone or of another version of Brain, is said by its own name, and raises
  # nothing.
  def self.lines(names)
    names.map do |key, given|
      kind, name = key.split(":", 2)
      next Gate::Line.theirs(given || key) unless I18n.exists?("restores.openings.#{kind}")

      values = { "door" => -> { { name: door(name) } }, **%w[ extension network ].index_with { -> { { name: Extension::Natives.title_of(name) } } }, "source" => -> { { name: name.split("/", 2).last } },
        "rule" => -> { { name: Gate::Line.id(name.split("/", 2).last), agent: given.to_s } } }[kind]&.call || { name: given.to_s }
      Gate::Line.say("restores.openings.#{kind}", **values)
    end.uniq
  end

  # The Core's doors have Brain's own names, an extension's the one it declares, and one that nobody here declares only its own.
  def self.door(name)
    return Gate::Line.say("configurations.doors.show.names.#{name}") if name.in?(DoorSetting::DOORS) || DoorSetting.retired?(name)

    setting = DoorSetting.new(door: name)
    setting.extension ? setting.title : name
  end
  private_class_method :door

  private
    def live
      @live ||= @leaving ? @leaving.openings.to_h { |key, row| [ key, held?(key) ? row : { **row, "on" => false } ] }.then { @back ? it : without_brought(it) } : {}
    end

    def without_brought(openings) = openings.to_h { |key, row| [ key, @brought.include?(key) ? { **row, "on" => false } : row ] }

    def said
      @said ||= if @back && @leaving&.last_closing then without_brought(@arriving.openings).merge(words)
      elsif @imported then live.except("auto_sync", *("backup_settings" unless @leaving&.chose_backup?))
      else live
      end
    end

    def imported_source?(key) = @imported && key.start_with?("source:")

    def goes_on?(key, row, today)
      if @imported && key.start_with?("extension:") then true
      # His yes was to the hosts he read, so one to others here is none there.
      elsif key.start_with?("network:") then today && today["on"] && today["declaration"] == row["declaration"]
      elsif imported_source?(key) then today ? today["on"] && today["target"] == row["target"] : @leaving
      else today&.fetch("on")
      end
    end

    def on?(openings, key) = !!openings.dig(key, "on")
    # A permission is in the agent's file or it is not on, whatever an answer says: taken out by hand, or with Desconectar, nothing
    # brings it back.
    def held?(key)
      return true unless key.start_with?("rule:")

      slug, rule = key.delete_prefix("rule:").split("/", 2)
      ((@held ||= {})[slug] ||= Harness::RulesFile.new(slug:, home: Harness.machine.home).held).include?(rule)
    rescue Harness::Refused
      (@unread ||= Set.new) << "rule:#{slug}/"
      false
    end

    def unread?(key) = @unread&.any? { key.start_with?(it) }

    def name_of(key) = @arriving.names[key] || @leaving&.names&.dig(key)

    def cut_off = live.keys.select { agent?(it) && (live[it]["tokens"] - Array(rows.dig(it, "tokens"))).any? }
    def agent?(key) = key.start_with?("agent:")
end
