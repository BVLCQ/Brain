# The folder of the packages, `<data>/extensions/`, as an install and a removal change it (P7-06, ADR-0030 item 47). Nothing is written into it
# file by file: a package is written whole beside it, judged there, and takes its place by one rename, so a start never finds half of
# one. One process at a time changes it. A folder that is not as Brain put it there has something of somebody's in it: it is set aside, out
# of what a start reads, and never deleted (ADR-0030 item 49).
module Extension::Shelf
  Declarative = Brain::Extensions::Declarative
  LOCK = "extensions_shelf"
  LEAVING = "extension-leaving-"
  # A folder that is set aside: whose it was, and when.
  STAMP = "%Y%m%d-%H%M%S%L"
  ASIDE = /\A(.+)-(\d{8}-\d{9})-\h{4}\z/

  class << self
    def alone(&)
      Brain::NativeExtensions.exclusively(LOCK, &)
    rescue Brain::NativeExtensions::Busy
      Declarative.refuse :install_busy
    end

    # By the disk, which may hold the name in other letters, or a link: something is there.
    def there?(name)
      root.present? && root.join(name).lstat.present?
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    # The fingerprint of what is there now, or nil when that is no package's folder.
    def digest_of(name)
      digest_at(root.join(name)) if root
    end

    def digest_at(folder)
      Declarative::Package.digest_of(Declarative::Files.read(folder))
    rescue Brain::Extensions::Refused
      nil
    end

    # What the package that is there says it needs, loaded or not and whatever else is in its folder; nil when that cannot be read. Nothing runs by
    # it: it only says who depends on whom.
    def manifest_of(name)
      file = root&.join(name, Declarative::Package::MANIFEST)
      return unless file && [ file.dirname, file ].none?(&:symlink?) && file.file? && file.size <= Declarative::Files::MAX_FILE_BYTES

      text = file.binread.force_encoding(Encoding::UTF_8)
      document = Declarative::StrictYaml.load(text, file: Declarative::Package::MANIFEST) if text.valid_encoding?
      Brain::Extensions::Manifest.parse(document.slice("name", "version", "requires_brain", "title", "requires", "requires_capability")) if document.is_a?(Hash) && document["name"] == name
    rescue Brain::Extensions::Refused, SystemCallError
      nil
    end

    # The texts in a folder of their own, by the package's name, for the block; what is left of it goes. What an install that died left
    # is swept first, since nobody else is here (`alone`).
    def beside(name, texts)
      sweep
      folder = arriving.join(SecureRandom.hex(6), name)
      folder.dirname.mkpath
      [ folder, *Declarative::Files::FOLDERS.select { |inner| texts.keys.any? { it.start_with?("#{inner}/") } }.map { folder.join(it) } ].each { Dir.mkdir(it, 0o700) }
      texts.each { |path, text| File.open(folder.join(path), File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.binmode.write(text) } }
      yield folder
    ensure
      sweep
    end

    # In its place, and out of it again when what follows fails.
    def put(folder, name)
      root.mkpath(mode: 0o700)
      Declarative.folders(root)
      Declarative.refuse :install_folder_taken, extension: name if there?(name)

      Brain::Updater::Durable.new.then { it.tree(folder); it.rename(folder, root.join(name)) }
    end

    def put_back(folder, name) = (File.rename(root.join(name), folder) if there?(name) && !folder.exist?)

    # Loads what was just put there, as a start would: this process has it at once, and the one that runs the jobs soon (catch_up).
    def load(package)
      registry.broken.delete(package.name)
      Declarative::Loader.new(registry, root).register(package)
      AutoSync.define
    end

    # The same for another version of one that is loaded: a registry with it in the old one's place takes the place of today's, whole, so whoever is
    # reading a page meanwhile finds one version or the other. One that does not register raises, and today's stays.
    def exchange(package)
      Brain::Extensions.registry = registry.without(package.name).tap { |fresh| fresh.broken.delete(package.name); fresh.add_package(package) }
      AutoSync.define
    end

    # An update that died between its two renames (a kill, a power cut) left in the packages' folder something else than what the row admits, and what it
    # admits set aside: each start puts that back before anything reads the folder, and what was in its place is set aside. With nothing set aside, nothing is asked.
    def mend
      return unless root && kept.directory? && ENV["BRAIN_CORE_ONLY"] != "1" && Extension.table_exists? && astray.any?

      Brain::NativeExtensions.exclusively(LOCK, wait: true) do
        astray.each do |name, aside|
          set_aside(name) if there?(name)
          bring_back(aside, name)
        end
      end
    rescue StandardError => error
      Rails.error.report(error, handled: true)
    end

    # A removed package's folder leaves its place whole, once whoever is installing has ended, and is deleted when it is what was admitted
    # (`digest`), loaded or not. It is looked at once it is out, so nothing put in it meanwhile goes with it. Its note goes last: while any of it is on
    # the disk, where it was or beside, the next start tries again. Until then the list has the one that did not leave its place, off.
    def take_away(name, digest)
      Brain::NativeExtensions.exclusively(LOCK, wait: true) do
        erase going(name)
        leave(name, digest) unless Extension.exists?(name:)
        FileUtils.rm_f(note_of(name).path)
      end
    rescue SystemCallError => error
      Rails.error.report(error, handled: true, context: { extension: name })
    end

    # Written before a removal commits, so one cut right after it is ended by the next start and does not leave a folder with no row, which no button removes.
    def note_leaving(name, digest, going: going(name).map { it.basename.to_s }) = note_of(name).write("name" => name, "digest" => digest, "going" => going)

    # Whether some of a removed one is on the disk still, though it had to go.
    def left?(name) = note_of(name).path.exist?

    # A note of one whose row is there is of a removal that did not happen: `take_away` leaves that one alone.
    def finish_leaving
      return unless root && ENV["BRAIN_CORE_ONLY"] != "1" && notes.any? && Extension.table_exists?

      notes.each do |note|
        name, digest = note.read.values_at("name", "digest")
        name ? take_away(name, digest) : FileUtils.rm_f(note.path)
      end
    rescue StandardError => error
      Rails.error.report(error, handled: true)
    end

    # Out of its place, whole, by a name with the time in it. Answers where.
    def set_aside(name)
      Dir.mkdir(kept, 0o700) unless kept.directory?
      aside = kept.join("#{name}-#{Time.current.strftime(STAMP)}-#{SecureRandom.hex(2)}")
      Brain::Updater::Durable.new.rename(root.join(name), aside)
      aside
    rescue SystemCallError
      bring_back(aside, name) if aside
      raise
    end

    # What is set aside of a package goes when it is Brain's own copy, by one of these fingerprints, one that a kill left before included: a start would
    # put it over a folder he changed since (`mend`). One with something of his in it stays.
    def drop_copies(name, digests)
      asides.select { it.basename.to_s[ASIDE, 1] == name && digests.include?(digest_at(it)) }.each { FileUtils.rm_rf(it) }
    rescue SystemCallError => error
      Rails.error.report(error, handled: true, context: { extension: name })
    end

    def bring_back(aside, name) = (File.rename(aside, root.join(name)) if aside.exist? && !there?(name))

    # The folders that are set aside now, and those that these events, of a removal, left there. What is left of Brain's own copy, on its way
    # out, is none of them.
    def asides = beside_kept - notes.flat_map { going(it.read["name"].to_s) }

    def asides_of(events)
      removed = events.select { it.action == "extension_removed" }.to_h { [ it.particulars["extension"], it.created_at.in_time_zone.strftime(STAMP) ] }
      removed.any? ? asides.select { |aside| aside.basename.to_s.match(ASIDE)&.then { |of| removed[of[1]]&.<=(of[2]) } } : []
    end

    # Where it is, as he reads it.
    def written(path) = path.to_s.sub(/\A#{Regexp.escape(Dir.home)}(?=\/)/, "~")
    def kept = root.dirname.join("#{root.basename}-set-aside")

    # The process of the jobs reads the packages when it starts, so one installed since is not there for a round yet, nor one it left out whose
    # folder is right again. Brain starts again for it, when nothing is at work, and once for each: one that a start does not load is on its
    # card, with the reason. Once it is there, or gone, it is one that may be asked for again.
    def catch_up
      return if ENV["BRAIN_CORE_ONLY"] == "1"

      missing = Extension.where(kind: "declarative").where.not(content_digest: nil).pluck(:name, :content_digest)
        .reject { |name, digest| registry.packages[name]&.digest == digest || !there?(name) || (registry.broken.key?(name) && digest_of(name) != digest) }.map { it.join("@") }
      waiting = asked & missing
      state.write("asked" => waiting) unless waiting == asked
      return if (missing - waiting).empty? || Update.job.running? || Extension::Natives.something_at_work?

      state.write("asked" => missing)
      Brain::NativeExtensions.restart
    end

    private
      # The packages whose folder is not what their row admits, each with the folder set aside that is.
      def astray
        Extension.uncached { Extension.where(kind: "declarative").where.not(content_digest: nil).pluck(:name, :content_digest) }.reject { |name, digest| digest_of(name) == digest }.filter_map do |name, digest|
          aside = asides.reverse.find { it.basename.to_s[ASIDE, 1] == name && digest_at(it) == digest }
          [ name, aside ] if aside
        end
      end

      # Brain's own copies are named in the note before any of them is touched: one half deleted is told by nothing else.
      def leave(name, digest)
        registry.forget(name)
        registry.broken.delete(name)
        AutoSync.define
        set_aside(name) if there?(name)
        own = beside_kept.select { it.basename.to_s[ASIDE, 1] == name && digest && digest_at(it) == digest }
        note_leaving(name, digest, going: own.map { it.basename.to_s }) if own.any?
        erase own
      end

      # With its folders made writable, for one that is not keeps what is in it. What does not go raises.
      def erase(folders)
        folders.each do |folder|
          folder.find { it.chmod(0o700) if it.lstat.directory? }
          FileUtils.rm_r(folder)
        end
      end

      # Of what is set aside, what a note says is going.
      def going(name) = Array(note_of(name).read["going"]).then { |names| beside_kept.select { it.basename.to_s.in?(names) } }
      def beside_kept = root && kept.directory? ? kept.children.select { it.directory? && !it.symlink? }.sort : []
      def notes = Update.directory.glob("#{LEAVING}*.json").sort.map { Update::State.new(it) }

      def root = Declarative.root
      def registry = Brain::Extensions.registry
      # On the same disk as the packages, and no folder of theirs, which a start reads.
      def arriving = root.dirname.join("#{root.basename}-arriving")
      def state = Update::State.new(Update.directory.join("extensions-restart.json"))
      def note_of(name) = Update::State.new(Update.directory.join("#{LEAVING}#{name}.json"))
      def asked = Array(state.read["asked"])
      def sweep = (FileUtils.rm_rf(arriving) unless arriving.symlink?)
  end
end
