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
class Backup::Restore::Openings
  # No switch, only settings: they are always today's.
  ALWAYS = %w[ backup_settings memory_setup ].freeze
  # Those of one row, which the Brain that comes may never have set.
  SET_ONCE = [ *ALWAYS, "auto_sync" ].freeze

  # `leaving` is nil for a Brain nobody can read any more: nothing is known to be on in it, so nothing is.
  def initialize(arriving, leaving, back:)
    @arriving, @leaving, @back = arriving, leaving, back
  end

  # Each opening of the one that comes, as it is to be.
  def rows
    @rows ||= (@arriving.openings.keys | (SET_ONCE & said.keys)).to_h do |key|
      row, today = @arriving.openings[key].to_h, said[key]
      after = { **row, **today.to_h, "on" => ALWAYS.include?(key) || !!(row["on"] && today&.fetch("on")) }
      after.merge!("tokens" => both = Array(row["tokens"]) & Array(today.to_h["tokens"]), "on" => both.any?) if agent?(key)
      [ key, after ]
    end
  end

  def to_write = rows.reject { |key, row| row == @arriving.openings[key] }

  # What changed in the Brain that leaves since a restore put it in place, with what the ones before it had changed: later restores
  # carry it, so the way back to any kept Brain knows it.
  def words
    return {} unless (closing = @leaving&.last_closing)

    now, left = @leaving.openings, closing["left"]
    closing["words"].merge((left.keys | now.keys).reject { left[it] == Backup::Restore::Side.mark_of(now[it]) }.index_with { now[it] })
  end

  # What he is told, by key. Off now and after; on now, off after; off now, on after; on, not as it was in the one that comes.
  def stays_off = named(@arriving.openings.keys.select { on?(@arriving.openings, it) && !on?(rows, it) && !on?(live, it) })
  def goes_off = named(live.keys.select { on?(live, it) && !on?(rows, it) && !agent?(it) })
  # Agents whose access of today does not work after, which may have had another one there.
  def reconnect = named(live.keys.select { agent?(it) && (live[it]["tokens"] - Array(rows.dig(it, "tokens"))).any? })
  def comes_on = named(rows.keys.select { on?(rows, it) && !on?(live, it) && !ALWAYS.include?(it) })
  def kept = named(to_write.keys.select { on?(rows, it) && !agent?(it) })

  def kept_keys? = live.key?("memory_setup")

  # Off sources that only one of the two has: no switch of them changes, and the list does.
  def sources_differ?
    ((live.keys | rows.keys) - (live.keys & rows.keys)).any? { it.start_with?("source:") && !on?(live, it) && !on?(@arriving.openings, it) }
  end

  # Each in his words, once.
  def self.say(names)
    names.map do |key, given|
      kind, name = key.split(":", 2)
      name = { "door" => -> { DoorSetting.new(door: name).title }, "extension" => -> { Extension::Natives.title_of(name) },
        "source" => -> { name.split("/", 2).last } }[kind]&.call || given
      I18n.t(kind, scope: "restores.openings", name:)
    end.uniq
  end

  private
    def live = @leaving ? @leaving.openings : {}

    def said
      @said ||= @back && @leaving&.last_closing ? @arriving.openings.merge(words) : live
    end

    def on?(openings, key) = !!openings.dig(key, "on")
    def agent?(key) = key.start_with?("agent:")
    # A yes to a door's payload opens nothing by itself, and is not named to him.
    def named(keys) = keys.reject { it.start_with?("approval:") }.index_with { @arriving.names[it] || @leaving&.names&.dig(it) }
end
