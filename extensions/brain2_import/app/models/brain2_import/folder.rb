module Brain2Import
  # The folder of a Brain 2 instance on the disk (spec/09 §1), looked at and never written: no lock, no cache, nothing. A part
  # reached by a link that leads out of the folder is refused by name, and so is one that does not read. Everything else under
  # `vault` and `config` is walked without following a link, and whatever does not come says why: he puts the folder away on the
  # strength of the report, so nothing in it stays behind unsaid.
  class Folder
    RAW = "vault/RAW"
    PROFILE = "vault/PROFILE"
    PARTS = { ledger: Ledger::PATH, plan: GoalsFile::PATH, plan_log: "vault/PLANNING/log.md", brain: Settings::BRAIN, watch: Settings::WATCH }.freeze
    PROGRAM = "brainlib"
    VERSION = "brainlib/__init__.py"
    # The file of his keys, which the import never opens: only the owner's own press on the page does (Keys).
    KEYS = "config/.env"
    LARGEST_ENV = 64.kilobytes

    # The folders the parts are in, followed as they are when one is a link inside the instance.
    FOLLOWED = %w[ vault vault/PROFILE vault/PLANNING vault/PROCESSED vault/PROCESSED/_ledger config ].freeze

    # Why a file that is no part and no original stays, by where it is; the first that matches. What Brain 2 wrote for itself is
    # `derived`: its screens, logs, locks and examples. Its keys are not opened by an import (`secrets`). The text the agent wrote of a document
    # is no copy of anything (Brain 2's AGENTS.md: PROCESSED is append-only), and Brain keeps its title and summary alone.
    PLACES = {
      %r{\Aconfig/[^/]*\.env\z} => "secrets",
      %r{\A(?:vault/logs|config/[^/]+\.(?:example|lock)|vault/PROCESSED/_ledger/(?:[^/]+\.lock|MIGRATED-ids))\z} => "derived",
      %r{\Avault/FRESH/notes/} => "notes",
      %r{\Avault/PROCESSED/(?!_ledger/).+\.md\z} => "processed",
      %r{\Avault/PROFILE/} => "profile"
    }.freeze
    FRESH = "vault/FRESH"

    # What a computer hides among his documents by itself; anything else hidden there may be his.
    SYSTEM = /\A(?:\.DS_Store|\.localized|\._.*|\.gitkeep|\.git|\.sync.*|\.Trash.*)\z/
    HIS = %r{\Avault/(?:RAW|PROFILE)/}

    # What changes by itself, or by opening the folder to look at it, is no other state of it.
    RESTLESS = %w[ hidden secrets derived ].freeze

    # Larger RAW files are not copied; the check report lists them with the limit (spec/09 §3).
    MAX_FILE_BYTES = 100 * 1024 * 1024

    # A file, or a link, a folder or anything else in it: `left_out` is why it does not come, nil for an original.
    Entry = Data.define(:path, :file, :stat, :left_out)

    attr_reader :root

    def initialize(root)
      @root = Pathname(root).expand_path
      raise Brain::Extensions::Refused.new(:import_folder_missing, field: "folder", folder: @root.basename.to_s.scrub) unless @root.join("vault").directory?

      @root = @root.realpath
      real("vault", :vault)
    rescue Errno::EACCES, Errno::EPERM
      refuse(:import_part_unreadable, :vault)
    end

    # The file a part is read from, or nil when the instance has none.
    def part(name)
      real(PARTS.fetch(name), name)&.tap { refuse(:import_part_broken, name) unless it.file? }
    end

    # What is in it, or an empty text when the instance has none. A text that is not UTF-8 stops the import here, before his yes.
    def text(name)
      part(name).then { it ? read(it, name) : "" }
    end

    # The bytes of the file of his keys, or nil when there is none.
    def keys
      keys_file&.then do |file|
        refuse(:import_part_broken, :keys) if file.size > LARGEST_ENV
        file.binread
      end
    end

    # What tells this state of the keys, and of the configuration that says whose they are, from another.
    def keys_stamp
      Digest::SHA256.hexdigest([ keys_file, part(:brain) ].compact.map { stamp(relative(it), it.stat) }.join("\0"))
    end

    # The curated profile text, PROFILE/*.md in name order.
    def profile
      profile_files.map { read(it, :profile).strip }.compact_blank.join("\n\n")
    end

    # Everything in it that is no part, in path order: the originals, and what stays out with its reason. A link is never followed, so
    # it can never pull a file from outside the instance into Brain (spec/09 §1).
    def entries
      parts = [ *PARTS.values, *profile_files.map { File.join(PROFILE, it.basename) } ].to_set
      %w[ vault config ].flat_map { walk(root.join(it), parts) }.sort_by(&:path)
    end

    # The text of one of Brain 2's own screens: empty when there is none, nil when it does not read or leads outside.
    def screen(path)
      path = root.join(FRESH, path)
      return "" unless path.exist? || path.symlink?

      path.read(encoding: "UTF-8").then { it if it.valid_encoding? } if path.file? && path.realpath.to_s.start_with?("#{root}/")
    rescue SystemCallError
      nil
    end

    # The sheets in one of the folders of those screens.
    def screens(folder)
      root.join(FRESH, folder).glob("*.md").sort.map { it.relative_path_from(root.join(FRESH)).to_s }
    end

    # What tells this state of the folder from another: each part's path, kind, size, time and file number.
    def fingerprint(entries = self.entries)
      parts = [ *PARTS.keys.filter_map { part(it) }, *profile_files ].map { stamp(relative(it), it.stat) }
      Digest::SHA256.hexdigest([ *parts, *entries.reject { RESTLESS.include?(it.left_out) }.map { stamp(it.path, it.stat) } ].join("\0"))
    end

    # The same for all of it, to tell whether anything in it changed since: Brain 2's program and the files of his keys too, which are
    # never opened for it, and each file's mode. Of what Brain 2 writes for itself, only that it is there: his may be running.
    def state
      quiet, watched = entries.reject { it.left_out == "hidden" }.partition { it.left_out == "derived" }
      own = [ *PARTS.keys.filter_map { part(it) }, *profile_files, *root.join(PROGRAM).glob("**/*").reject { it.each_filename.include?("__pycache__") }.sort ]
      stats = [ *own.map { [ relative(it), it.lstat ] }, *watched.map { [ it.path, it.stat ] } ]
      Digest::SHA256.hexdigest([ *quiet.map(&:path), *stats.map { |path, stat| "#{stamp(path, stat)}\t#{stat.mode}" } ].join("\0"))
    end

    # Brain 2's version, as its own file says it: read as text, never run. nil when the folder does not say.
    def version
      path = root.join(VERSION)
      path.binread(4096).to_s[/^__version__\s*=\s*["'](\d+(?:\.\d+){1,3})["']/, 1] if path.file? && !path.symlink? && path.realpath.to_s.start_with?("#{root}/")
    rescue SystemCallError
      nil
    end

    # The files of Brain 2's own program, none when the folder has only the data. A link is never followed.
    def program
      top = root.join(PROGRAM)
      return [] if top.symlink? || !top.join("model.py").file?

      top.glob("**/*").select { it.lstat.file? && it.each_filename.none?("__pycache__") }.sort
    end

    private
      def keys_file = real(KEYS, :keys)&.tap { refuse(:import_part_broken, :keys) unless it.file? }

      def profile_files
        folder = real(PROFILE, :profile) or return []
        refuse(:import_part_broken, :profile) unless folder.directory?

        folder.glob("*.md").reject(&:symlink?).select(&:file?).sort.each { refuse(:import_part_unreadable, :profile) unless it.readable? }
      end

      def read(path, name)
        path.read(encoding: "UTF-8").tap { refuse(:import_part_broken, name) unless it.valid_encoding? }
      end

      def walk(path, parts)
        name = path.relative_path_from(root).to_s
        return [] if parts.include?(name) || !(path.exist? || path.symlink?)
        return path.children.flat_map { walk(it, parts) } if FOLLOWED.include?(name) && inside?(path)

        stat = path.lstat
        reason = left_out(path.to_s, name, stat)
        entry = Entry.new(path: relative(path), file: path.to_s, stat:, left_out: reason)
        if name == FRESH && reason.nil? then [ entry.with(left_out: "derived"), *walk(path.join("notes"), parts) ]
        elsif reason.nil? && stat.directory? then path.children.flat_map { walk(it, parts) }
        else [ entry ]
        end
      end

      def inside?(path)
        path.directory? && path.realpath.to_s.start_with?("#{root}/")
      end

      def real(path, name)
        found = root.join(path).realpath
        refuse(:import_link_outside, name) unless found.to_s.start_with?("#{root}/")
        refuse(:import_part_unreadable, name) unless open?(found)
        found
      rescue Errno::ENOENT
        refuse(:import_link_outside, name) if root.join(path).symlink?
      rescue Errno::ELOOP
        refuse(:import_link_outside, name)
      rescue Errno::ENOTDIR
        refuse(:import_part_broken, name)
      rescue Errno::EACCES, Errno::EPERM
        refuse(:import_part_unreadable, name)
      end

      def open?(path)
        File.readable?(path) && (!File.directory?(path) || File.executable?(path))
      end

      def left_out(path, name, stat)
        readable = name.dup.force_encoding(Encoding::UTF_8)
        place = PLACES.find { |pattern, _| pattern.match?(readable) }&.last if readable.valid_encoding?

        if place == "secrets" then place
        elsif stat.symlink? then "symlink"
        elsif !readable.valid_encoding? then "name"
        elsif File.basename(path).start_with?(".") then HIS.match?(readable) && !SYSTEM.match?(File.basename(readable)) ? "hidden_his" : "hidden"
        elsif !stat.file? && !stat.directory? then "not_a_file"
        elsif !open?(path) then "unreadable"
        elsif place == "derived" then place
        elsif stat.directory? then nil
        elsif !name.start_with?("#{RAW}/") then place || "other"
        elsif stat.size > MAX_FILE_BYTES then "too_large"
        end
      end

      def relative(path)
        Pathname(path).relative_path_from(root).to_s.delete_prefix("vault/").force_encoding(Encoding::UTF_8).scrub
      end

      def stamp(path, stat)
        [ path, stat.ftype, stat.size, stat.mtime.to_r, stat.ino ].join("\t")
      end

      def refuse(reason, part)
        raise Brain::Extensions::Refused.new(reason, field: "folder", part: I18n.t("brain2_import.parts.#{part}"))
      end
  end
end
