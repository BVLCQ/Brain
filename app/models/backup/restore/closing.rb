# What he closed stays closed (P6-05c, ADR-0025 item 25). A copy is of a day when a door, Auto-sync, a source, an extension,
# memory or an agent's token was still open; he may have closed it since. One rule for all of them: **what the Brain that leaves
# said last of an opening, since the two parted, is what the one that comes may have open.** One it closed, or narrowed, is
# closed here, by the domain's own methods and with their events, and he turns it on again where it lives. One it said nothing
# of comes as it was.
#
# It runs at the first start on the new databases, before Brain serves a request or runs a job (Backup::Restore.arrive),
# so nothing opens for a moment either. Its event keeps what the Brain that left said, so a later restore still knows it.
# Where and when the copies are made goes by the same rule: his last word on it stands, or the next copy of everything would go
# to a folder he had moved away from.
class Backup::Restore::Closing
  ACTION = "restore_kept_closed"
  SOURCE = "restauração"
  # Not an opening, and never closed: the folder and the hours of the copies, which stay as he last set them.
  SETTINGS = "backup_settings"
  # How long the page says what stayed closed.
  TOLD_FOR = 30.days

  class << self
    # What of `arriving` closes, how far it was open by key, given the last words of the Brain that leaves. Of a Brain nobody
    # can read any more there are none, and everything closes.
    def of(arriving, words)
      return arriving.open.except(SETTINGS) if words.nil?

      arriving.open.select { |key, how| words.key?(key) && (words[key].nil? || (how - words[key]).any?) }
    end

    # Closes them, once for each restore that went live. A failure leaves the databases as they came, and raises.
    def settle(state = Backup::Restore.job.read)
      return unless due?(state)

      words = words_of_the_one_that_left(state)
      Current.set(presence: "system") do
        ApplicationRecord.transaction do
          arriving = Backup::Restore::Side.live
          closed = of(arriving, words)
          closed.each_key { it == SETTINGS ? Preference.current.keep_backup(JSON.parse(words.fetch(it).first), source: SOURCE) : close(it) }
          tell state, words, closed.keys.to_h { [ it, arriving.agents[it] ] }
        end
      end
    end

    # Each opening in his words, the agent's name for a token.
    def names(keys)
      keys.map do |key, agent|
        kind, name = key.split(":", 2)
        name = { "door" => -> { DoorSetting.new(door: name).title }, "extension" => -> { Brain::Extensions.registry.manifest(name)&.title || name },
          "source" => -> { name.split("/", 2).last }, "token" => -> { agent } }[kind]&.call
        I18n.t(kind, scope: "restores.openings", name:)
      end.uniq
    end

    # What the last restore closed and is closed still, for a while after it: key => the agent's name for a token.
    def standing
      open = Backup::Restore::Side.live.open if told.any?
      told.reject { |key, _| open.key?(key) }
    end

    # What the last one kept as he had left it, for that while.
    def told = last.then { it&.created_at&.after?(TOLD_FOR.ago) ? it.particulars["closed"].to_h : {} }

    # The event of the last one, or nil.
    def last = Event.where(action: ACTION).order(:id).last

    private
      def due?(state) = Backup::Restore.arrived?(state) && last&.particulars.to_h["restore"] != state["id"]

      def words_of_the_one_that_left(state)
        left = Backup::Restore.directory.join("kept-#{state["id"]}", "storage", Backup::Restore::Preparation.primary)
        Backup::Restore::Side.at(left) { it.last_words(since: it.parted_from(Backup::Restore::Side.live)) }
      rescue SQLite3::Exception, SystemCallError => error
        Rails.error.report(error, handled: true)
        nil
      end

      def close(key)
        kind, name = key.split(":", 2)
        case kind
        when "door" then DoorSetting.find_by!(door: name).turn_off(source: SOURCE)
        when "auto_sync" then Preference.current.stand_auto_sync_down(source: SOURCE)
        when "developer_mode" then Preference.current.turn_off_developer_mode(source: SOURCE)
        when "extension" then turn_off name
        # It has no switch of its own on a page: its extension's is the one he turns on again.
        when "memory" then turn_off Memory.provider&.extension
        when "source" then Source.find_by!(**%i[ kind key ].zip(name.split("/", 2)).to_h).stand_down(source: SOURCE)
        when "token" then AccessToken.active.find { Backup::Restore::Side.mark_of(it.token_digest) == name }&.revoke
        when "approval" then Approval.active.find { it.created_at_before_type_cast.to_s == name }&.withdraw(source: SOURCE)
        end
      end

      def turn_off(extension)
        row = Extension.on.find_by(name: extension) or return
        row.native? ? Extension::Natives.turn_off(row.name, source: SOURCE) : row.turn_off(source: SOURCE)
      end

      def tell(state, words, closed)
        Event.create! action: ACTION, eventable_type: Backup::Restore.name, prov: "sistema", source: "painel", occurred_on: Current.today,
          presence: "system", actor_kind: "system", particulars: { restore: state["id"], closed:, words: words.to_h, any: closed.any? }
      end
  end
end
