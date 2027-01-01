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
          openings = Backup::Restore::Openings.new(Backup::Restore::Side.live.remember, leaving, back: state.dig("plan", "files_from").present?, brought: state.dig("plan", "brought").to_a,
            imported: state.dig("plan", "import").present?)
          changed = openings.to_write
          # The consent to the copies' folder is today's too, whatever moving the folder made of it.
          changed["door:#{Backup::KIND}"] = openings.rows["door:#{Backup::KIND}"] if changed.key?("backup_settings")
          shut = changed.compact.reject { |key, row| written?(key, row, leaving) }.keys
          tell state, openings, unread: leaving.nil?, shut:
        end
      end
    end

    # What the last restore left off and is off still, for a while after it, by why: stays_off, goes_off, apart, reconnect, unread. One made
    # before a door was no more may name it, and there is nothing of it to turn on.
    def standing
      open = Backup::Restore::Side.live.openings if told.any?
      told.slice("stays_off", "goes_off", "apart", "reconnect", "unread").transform_values { |names| names.reject { |key, _| DoorSetting.retired?(key.delete_prefix("door:")) || open.dig(key, "on") } }.compact_blank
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

      # One that its own record refuses, of an extension that is gone or with something in it that cannot be read, is shut in its row
      # alone, and named with those that are off: it never stays on, and never keeps Brain from coming up, there or on the way back.
      def written?(key, row, leaving)
        ApplicationRecord.transaction(requires_new: true) { write(key, row, leaving) }
        true
      rescue StandardError => error
        Rails.error.report(error, handled: true)
        shut(*key.split(":", 2))
        false
      end

      def shut(kind, name = nil)
        named = ->(records, &said) { records.select { said.call(it).to_s.scrub == name } }
        case kind
        when "backup_settings"
          limits = Preference.current.agent_limits.presence
          Preference.update_all(export_defaults: { Preference::LETTER_KEYS => (false unless Preference.current.letter_keys?), Preference::AgentLimits::KEY => limits }.compact)
        when "agent_limits" then Preference.update_all(export_defaults: Preference.current.export_defaults.to_h.merge(Preference::AgentLimits::KEY => Autonomy::Limits.closed))
        when "auto_sync" then Preference.update_all(auto_sync: {})
        when "developer_mode" then Preference.update_all(developer_mode: false)
        when "memory_setup" then [ MemorySetup.all, Credential.where("key LIKE 'memory.%'") ].each(&:delete_all)
        when "door" then named.(DoorSetting.all, &:door).each { it.update_columns(enabled: false) }
        when "extension" then named.(Extension.all, &:name).each { it.update_columns(enabled: false) && Phone::Way.left_by(it.name) }
        when "network" then shut_network name
        when "source" then named.(Source.all) { "#{it.kind}/#{it.key}" }.each { it.update_columns(enabled: false) }
        when "repository" then named.(Repository.all) { Backup::Restore::Side.mark_of(it.path) }.each(&:delete)
        when "agent" then AccessToken.active.each { it.update_columns(revoked_at: Time.current) if name.in?([ it.harness&.slug, "/#{it.name.scrub}" ]) }
        when "device" then named.(Device.where(status: "autorizado")) { Backup::Restore::Side.mark_of(it.session_digest) }.each { it.update_columns(status: "retirado", taken_away_at: Time.current) }
        when "approval" then named.(Approval.active, &:created_at_before_type_cast).each { it.update_columns(withdrawn_at: Time.current) }
        end
      end

      # The copy's yes is an event, still in force the day he turns the extension on again: it is taken back by one more, on the row
      # alone, as nothing of the record can be counted on here.
      def shut_network(name)
        Credential.of_extension(name).delete_all
        ids = Extension.pluck(:id, :name).filter_map { |id, said| id if said.to_s.scrub == name }
        ids.each { record "extension_egress_closed", { extension: name }, type: Extension.name, id: it }
        shut "extension", name
      end

      # A kind with no settings is written only to close it.
      def write(key, row, leaving)
        kind, name = key.split(":", 2)
        on, chosen, source = row["on"], row.except("on"), SOURCE
        case kind
        when "backup_settings" then Preference.current.keep_backup(chosen, source:)
        when "agent_limits" then Preference.current.keep_agent_limits(chosen["choices"], source:)
        when "auto_sync" then Preference.current.keep_auto_sync(chosen.merge("enabled" => on), source:)
        when "developer_mode" then Preference.current.turn_off_developer_mode(source:)
        when "memory_setup" then MemorySetup.current.keep(chosen.except("keys"), keys: leaving&.openings&.key?("memory_setup") ? leaving.memory_keys : copied_memory_keys, source:)
        when "door" then DoorSetting.find_by!(door: name).keep(on:, consent: chosen["consent"], source:)
        when "extension" then turn_off name
        when "network" then Extension.find_by!(name:).keep_network(on:, keys: leaving&.extension_keys.to_h, source:)
        when "source" then Source.find_by!(**%i[ kind key ].zip(name.split("/", 2)).to_h).keep(enabled: on, **chosen.symbolize_keys, source:)
        when "repository" then Repository.find { Backup::Restore::Side.mark_of(it.path) == name }.remove(source:)
        when "agent" then revoke Backup::Restore::Side.live.openings.dig(key, "tokens") - chosen["tokens"]
        # The row alone, said by this restore's own event: Tirar o acesso is his act, and stays there for him to press (ADR-0035 item 11).
        when "device" then shut kind, name
        when "rule" then Question.where(answer: Question::ALLOW_ALWAYS).select { it.grant == name }.each { it.take_rule_back(source:) }
        when "approval" then Approval.active.find { it.created_at_before_type_cast.to_s == name }.withdraw(source:)
        end
      end

      # The copy's own keys, as they are stored, but for the one of a server that is not Brain's: its address stays behind (P5-14).
      def copied_memory_keys
        keys = Credential.where("key LIKE 'memory.%'").where.not(key: MemorySetup.credential_key(MemorySetup::SERVER))
        Credential.connection.select_rows(keys.select(:key, :value).to_sql).to_h
      end

      def revoke(marks) = AccessToken.active.select { Backup::Restore::Side.mark_of(it.token_digest).in?(marks) }.each { it.revoke(source: SOURCE) }

      # One that depended on another may be off already.
      def turn_off(extension)
        row = Extension.switched_on.find_by(name: extension) or return
        row.native? ? Extension::Natives.turn_off(row.name, source: SOURCE) : row.turn_off(source: SOURCE)
      end

      def tell(state, openings, unread:, shut:)
        off = { (unread ? :unread : :stays_off) => openings.stays_off.merge(openings.named(shut)), goes_off: openings.goes_off, apart: openings.sources_apart, reconnect: openings.reconnect }
        record ACTION, { restore: state["id"], **off, kept: openings.kept.keys, any: off.values.any?(&:any?),
          words: openings.words, left: Backup::Restore::Side.live.openings.transform_values { Backup::Restore::Side.mark_of(it) } }, type: Backup::Restore.name
      end

      def record(action, particulars, type:, id: nil)
        Event.create! action:, particulars:, eventable_type: type, eventable_id: id, prov: "sistema", source: "painel", occurred_on: Current.today, presence: "system", actor_kind: "system"
      end
  end
end
