# What he closed stays closed, and what he set stays as he set it (P6-05c, ADR-0025 item 25): Backup::Restore::Openings says what
# is to be on, and this writes it, by the domain's own methods and with their events, at the first start on the new databases,
# before Brain serves a request or runs a job (Backup::Restore.arrive). So nothing opens for a moment either.
#
# Its event keeps a mark of each opening as it left them, and what had changed before: what a way back goes by.
class Backup::Restore::Closing
  ACTION = "restore_kept_closed"
  SOURCE = "restauração"
  # How long the page says what is off.
  TOLD_FOR = 30.days

  class << self
    # Once for each restore that went live. A failure leaves the databases as they came, and raises.
    def settle(state = Backup::Restore.job.read)
      return unless due?(state)

      leaving = the_one_that_left(state)
      Current.set(presence: "system") do
        ApplicationRecord.transaction do
          openings = Backup::Restore::Openings.new(Backup::Restore::Side.live.remember, leaving, back: state.dig("plan", "files_from").present?)
          changed = openings.to_write
          # The consent to the copies' folder is today's too, whatever moving the folder made of it.
          changed["door:#{Backup::KIND}"] = openings.rows["door:#{Backup::KIND}"] if changed.key?("backup_settings")
          changed.compact.each { |key, row| write(key, row, leaving) }
          tell state, openings, unread: leaving.nil?
        end
      end
    end

    # What the last restore left off and is off still, for a while after it, by why: stays_off, goes_off, reconnect, unread.
    def standing
      open = Backup::Restore::Side.live.openings if told.any?
      told.slice("stays_off", "goes_off", "reconnect", "unread").transform_values { |names| names.reject { |key, _| open.dig(key, "on") } }.compact_blank
    end

    # What the last one said, for that while.
    def told = last.then { it&.created_at&.after?(TOLD_FOR.ago) ? it.particulars : {} }

    # The event of the last one, or nil.
    def last = Event.where(action: ACTION).order(:id).last

    # The Brain that this restore took the place of, read whole, or nil when it cannot be.
    def the_one_that_left(state)
      Backup::Restore::Side.at(Backup::Restore.directory.join("kept-#{state["id"]}", "storage", Backup::Restore::Preparation.primary), &:remember)
    rescue SQLite3::Exception, SystemCallError => error
      Rails.error.report(error, handled: true)
      nil
    end

    private
      def due?(state) = Backup::Restore.arrived?(state) && last&.particulars.to_h["restore"] != state["id"]

      # A kind with no settings is written only to close it.
      def write(key, row, leaving)
        kind, name = key.split(":", 2)
        on, chosen, source = row["on"], row.except("on"), SOURCE
        case kind
        when "backup_settings" then Preference.current.keep_backup(chosen, source:)
        when "auto_sync" then Preference.current.keep_auto_sync(chosen.merge("enabled" => on), source:)
        when "developer_mode" then Preference.current.turn_off_developer_mode(source:)
        when "memory_setup" then MemorySetup.current.keep(chosen.except("keys"), keys: leaving.memory_keys, source:)
        when "door" then DoorSetting.find_by!(door: name).keep(on:, consent: chosen["consent"], source:)
        when "extension" then turn_off name
        when "source" then Source.find_by!(**%i[ kind key ].zip(name.split("/", 2)).to_h).keep(enabled: on, **chosen.symbolize_keys, source:)
        when "repository" then Repository.find { Backup::Restore::Side.mark_of(it.path) == name }.remove(source:)
        when "agent" then revoke Backup::Restore::Side.live.openings.dig(key, "tokens") - chosen["tokens"]
        when "rule" then Question.where(answer: Question::ALLOW_ALWAYS).select { it.grant == name }.each { it.take_rule_back(source:) }
        when "approval" then Approval.active.find { it.created_at_before_type_cast.to_s == name }.withdraw(source:)
        end
      end

      def revoke(marks) = AccessToken.active.select { Backup::Restore::Side.mark_of(it.token_digest).in?(marks) }.each { it.revoke(source: SOURCE) }

      # One that depended on another may be off already.
      def turn_off(extension)
        row = Extension.on.find_by(name: extension) or return
        row.native? ? Extension::Natives.turn_off(row.name, source: SOURCE) : row.turn_off(source: SOURCE)
      end

      def tell(state, openings, unread:)
        off = { (unread ? :unread : :stays_off) => openings.stays_off, goes_off: openings.goes_off, reconnect: openings.reconnect }
        Event.create! action: ACTION, eventable_type: Backup::Restore.name, prov: "sistema", source: "painel", occurred_on: Current.today,
          presence: "system", actor_kind: "system", particulars: { restore: state["id"], **off, kept: openings.kept.keys, any: off.values.any?(&:any?),
            words: openings.words, left: Backup::Restore::Side.live.openings.transform_values { Backup::Restore::Side.mark_of(it) } }
      end
  end
end
