# What an import into a Brain that has records would do now (P9-01c): what the gate shows, what its ticket binds, and what then starts,
# as the other two switches have it (Backup::Restore::Plan). The Brain that would come is not made yet, so what is said of it is what
# was found in his folder; and of this one, that all of it leaves, how much there is, and what becomes of each thing that is not a record.
class Backup::Restore::ImportPlan < Backup::Restore::Plan
  # The imported Brain's openings, as far as his folder says them: the extensions that come on with it, the sources, the copies' day and
  # number, and Auto-sync's time. Each is what the import writes (Brain2::Writer).
  Expected = Data.define(:openings, :names, :last_closing) do
    class << self
      def of(found, importer)
        sources = found["source_kinds"].select { |_key, kind| Source.kinds.include?(kind) }
        readers = sources.filter_map { |_key, kind| Source::Kind.find(kind)&.extension }
        extensions = [ importer, *found["extensions"], *readers ].uniq
        new(openings: { "backup_settings" => backup(found["backup"]), "auto_sync" => auto_sync(found["routine"]), **extensions.to_h { [ "extension:#{it}", { "on" => true } ] }, **sources.to_h { source(*it) } }, names: {}, last_closing: nil)
      end

      private
        def backup(read)
          fresh = Backup::Settings.new({})
          { "on" => true, **fresh.state, **fresh.offered(read) }
        end

        def auto_sync(read)
          { "on" => false, **AutoSync::Settings.new("times" => read.to_h.values).state.except("enabled") }
        end

        def source(key, kind, on, fields)
          words = Brain2::SourceWords.new(fields)
          [ "source:#{kind}/#{key}", { "on" => on && words.narrowing_lost.empty?, "target" => Source.normalize_value_for(:target, words.line) } ]
        end
    end
  end

  # `found` is what is in his folder (Brain2::Import::Found).
  def initialize(found)
    @found, @importer = found, Brain2::Import.importer_name
    @live = Backup::Restore::Side.live
    @openings = Backup::Restore::Openings.new(Expected.of(found.to_h["found"], @importer), @live, back: false, imported: true)
  end

  def to_h
    { **@found.to_h, "lines" => lines, "openings" => Backup::Restore::Side.mark_of(@openings.rows), "after" => Backup::Restore.job.read&.dig("id") }
  end

  def lines
    @lines ||= [ tell(:replaces), *leaves, *imported_before, tell(:keeps), tell(:meanwhile), say(:restarts), *@found.lines(alone: false),
      *stays, *sources, *switches, left_behind, (tell(:memory) if @openings.kept_keys? || Memory::Document.exists?) ].compact
  end

  def start(by:)
    found = @found.to_h["found"]
    Backup::Restore.from_import({ "folder" => @found.folder, "importer" => @importer, **found.slice("fingerprint", "bytes") }, by:)
  end

  private
    # How much of his there is here, by its kind, and the files that are nowhere else once this Brain is let go.
    def leaves
      parts = parts_of(counted.index_with { @live.records(it, only: ONLY[it]).size }.reject { |_, count| count.zero? })
      moved = Original.where(origin: "movido").count
      [ (tell(:leaves, what: sentence(parts)) if parts.any?), (say(:moved, count: moved) if moved.positive?) ]
    end

    def imported_before
      report = Brain2::Import.report
      [ (tell(:again, at: at(report.at)) if report) ]
    end

    # What is this computer's. The day and the number of the copies are Brain 2's only where he never set them here, and only those that
    # Backup offers.
    def stays
      schedule = @openings.rows["backup_settings"].slice("weekday", "keep")
      same = schedule == @live.openings["backup_settings"].slice("weekday", "keep")
      memory = @live.memory_keys.any? ? :memory_with_keys : :memory if @openings.kept_keys?

      [ tell(:stays, what: sentence(parts(:staying, :sign_in, memory, same ? :copies : :copies_place))),
        (schedule_there(**schedule.symbolize_keys) unless same),
        tell(:copies_kept), (tell(:packages) if Backup::Restore::Packages.here.any?) ]
    end

    def schedule_there(weekday:, keep:)
      weekday = Gate::Line.id(I18n.t("configurations.backup.show.weekdays")[weekday - 1])
      read = @found.to_h["found"]["backup"]
      *keeps, most = Backup::Settings::KEEPS

      if read.key?("keep") && read["keep"] != keep then tell(:copies_day_there, weekday:, keep:, keeps:, most:)
      elsif read.key?("weekday") && read["weekday"] != @openings.rows.dig("backup_settings", "weekday") then tell(:copies_number_there, weekday:, keep:)
      else tell(:copies_as_there, weekday:, keep:)
      end
    end

    def sources
      { sources_on: @openings.sources_on, sources_off: @openings.stays_off, sources_apart: @openings.sources_apart }
        .map { |line, names| tell(line, what: sentence(Backup::Restore::Openings.lines(names))) if names.any? }
    end

    # What his folder's own lines do not say already: what reads his sources, what goes off, and who has to be connected again.
    def switches
      readers = @openings.comes_on.select { |key, _| key.start_with?("extension:") }.except(*@found.to_h["found"]["extensions"].map { "extension:#{it}" })
      goes_off = @openings.goes_off
      agents = [ *@openings.reconnect.values, *@openings.reconnect_some.values ].uniq.sort
      [ (tell(:reads, what: sentence(Backup::Restore::Openings.lines(readers))) if readers.any?),
        (tell(:goes_off, what: sentence(Backup::Restore::Openings.lines(goes_off))) if goes_off.any?),
        (tell(:reconnect, agents: sentence(agents)) if agents.any?),
        (say(:unread_rules, agents: sentence(@openings.unread_rules.sort)) if @openings.unread_rules.any?) ]
    end

    # What he set or pasted here that the import does not bring. What it brings just the same is in both.
    def left_behind
      set = @live.preferences
      left = { keys: @live.records("credentials", only: ONLY["credentials"]).any?, theme: set["theme"] != "auto", number_keys: set["number_keys"].any?,
        letter_keys: set.dig("export_defaults", Preference::LETTER_KEYS) == false,
        exports_folder: set.dig("export_defaults", Export::Defaults::KEY, "folder").present?, **auto_sync, doors: destinations.any? }
      names = [ *parts(:left, *left.select { |_, there| there }.keys), *Backup::Restore::Openings.lines(@openings.only_here) ]
      tell(:not_carried, what: sentence(names)) if names.any?
    end

    # Turned on or off is no setting: that goes off, and is said with what does.
    def auto_sync
      here, there = [ @live.openings["auto_sync"], @openings.rows["auto_sync"] ].map { AutoSync::Settings.new(it).state }
      { auto_sync_times: (here["times"] - there["times"]).any?, auto_sync: here.except("enabled", "times") != there.except("enabled", "times") }
    end

    def destinations
      brought = { "opportunity_drive" => Array(@found.to_h["found"]["opportunity_folder"]) }
      DoorSetting.pluck(:door, :destinations).reject { |door, places| places.blank? || places == brought[door] }
    end

    def parts(group, *keys) = keys.compact.map { tell("#{group}.#{it}") }

    def tell(key, **) = Gate::Line.say("imports.replace.#{key}", **)
end
