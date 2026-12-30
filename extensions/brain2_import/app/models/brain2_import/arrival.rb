module Brain2Import
  # What the Core asks of this extension when the owner imports from Brain's page (`instance_import`, spec/11 §3): to say what is
  # in the folder he typed, and to bring it. The page, his yes, the live job and the report are the Core's.
  class Arrival
    # The Brain 2 this importer was last checked against (docs/reference/v2). A newer one is imported all the same: what it
    # brings that is not known here stays in the history, and he is told so.
    CHECKED = "2.63.4"
    NAMED = 5

    class << self
      # What is there, in counts: he reads it before he says yes, and `fingerprint` binds his yes to it.
      def look(folder)
        instance = Instance.new(folder)
        ledger, version = instance.ledger, instance.folder.version
        raise Brain::Extensions::Refused.new(:import_nothing_there, field: "folder") if ledger.records.empty?

        plan, settings = instance.goals.goals, instance.settings.to_h
        { "name" => instance.root.basename.to_s.scrub, "fingerprint" => instance.fingerprint, "version" => version,
          "newer" => version.present? && Gem::Version.new(version) > Gem::Version.new(CHECKED),
          "events" => ledger.records.size, "goals" => plan.size, "projects" => plan.sum { it["projects"].size },
          "files" => instance.originals.size, "bytes" => instance.originals.sum { File.size(it["file"]) }, "sources" => settings["sources"].size,
          "left_out" => named(instance.skipped_files, "reason", "path"), "set_aside" => set_aside(instance),
          "source_kinds" => settings["sources"].map { it.values_at("key", "kind", "enabled", "fields") }, "backup" => settings["backup"],
          "routine" => settings["routine"], "opportunity_folder" => settings["opportunity_folder"], "extensions" => Ledger::EXTENSIONS.select { ledger.for(it).any? } }
      end

      # Imports it, in one transaction whose last act is the block's, given what the report counts. A folder that is not as he saw
      # it, before the import reads it or by the time it ends, stops everything.
      def bring(folder, fingerprint:)
        import = Import::V2.new(folder)
        refuse_changed unless import.instance.fingerprint == fingerprint

        import.run do |result|
          refuse_changed unless Folder.new(folder).fingerprint == fingerprint
          yield result.merge(version: import.instance.folder.version, files: import.instance.originals.size + import.instance.skipped_files.size)
        end
      rescue SystemCallError
        as_he_saw_it?(folder, fingerprint) ? raise : refuse_changed
      end

      # Each goal's progress and health as Brain 2 itself works them out, or why there are none (OwnGoals#read). `copy` is a folder
      # that the Core made for it, and the block runs a script there and answers what it printed.
      def goals(folder, copy:, fingerprint:, &)
        OwnGoals.new(Folder.new(folder), copy:).read(fingerprint, &)
      end

      # What tells the folder as it is now from any other state of it, the program and the file of his keys included.
      def state(folder) = Folder.new(folder).state

      # What of this computer is this Brain 2's, of what the Core read there (Running#sort): for the switch, which stops it. The block is
      # the Core's, and answers where an address leads, or nil.
      def running(folder, **computer, &) = Running.new(folder).sort(**computer, &)

      # Whether a server an agent has under Brain 2's name is this one's, by what the Core read of its entry and nothing else of the file (P9-03b).
      def registered?(folder, command:, args:, home:, &) = Running.new(folder).registered?(command, args, home, &)

      # Whether an icon opens this one, by the text the Core read inside it, and whether a program is its `brain`, by where it leads (P9-03c).
      def icon?(folder, text) = Running.new(folder).icon?(text)
      def program?(folder, path, &) = Running.new(folder).program?(path, &)

      # Which keys his Brain 2 has, by name: what each one opened there, whether its two files say the same of it, and how many
      # lines are not shown. Never a value. `hosts` are each provider's own; `stamp` binds his yes to it.
      def keys(folder, hosts:)
        folder = Folder.new(folder)
        stamp = folder.keys_stamp
        keys = Keys.of(folder)
        settings = Settings.read(brain: folder.text(:brain), watch: "")

        { "name" => folder.root.basename.to_s.scrub, "stamp" => stamp, "hidden" => keys.hidden, "unread" => keys.unread, **keys.sorted(settings.memory, hosts:) }
      end

      # The values of these names, for the Core to store at once. A file that is not as he saw it gives none.
      def key_values(folder, stamp:, names:)
        folder = Folder.new(folder)
        keys = Keys.of(folder)
        refuse_changed unless folder.keys_stamp == stamp
        keys.values_of(names)
      end

      private
        # What the plan, its log, the config and the ledger say that becomes no record, by the rule the report names each under.
        def set_aside(instance)
          named(instance.left + instance.settings.skipped_sources.map { { "record" => it["key"], "rule" => "source_incomplete" } }, "rule", "record")
        end

        # How many of each, and the first of them by name: the gate is read at once, and the report names them all.
        def named(things, by, name)
          things.group_by { it[by] }.transform_values { |ones| { "count" => ones.size, "names" => ones.first(NAMED).map { it[name].to_s.scrub } } }
        end

        def as_he_saw_it?(folder, fingerprint)
          Folder.new(folder).fingerprint == fingerprint
        rescue SystemCallError, Brain::Extensions::Refused
          false
        end

        def refuse_changed
          raise Brain::Extensions::Refused.new(:import_folder_changed, field: "folder")
        end
    end
  end
end
