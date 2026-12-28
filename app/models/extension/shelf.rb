# The folder of the packages, `<data>/extensions/`, as an install and a removal change it (P7-06, ADR-0030 item 47). Nothing is written into it
# file by file: a package is written whole beside it, judged there, and takes its place by one rename, so a start never finds half of
# one. One process at a time changes it.
module Extension::Shelf
  Declarative = Brain::Extensions::Declarative
  LOCK = "extensions_shelf"

  class << self
    def alone(&)
      Brain::NativeExtensions.exclusively(LOCK, &)
    rescue Brain::NativeExtensions::Busy
      Declarative.refuse :install_busy
    end

    # By the disk, which may hold the name in other letters, or a link: something is there.
    def there?(name)
      root.join(name).lstat.present?
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    # The fingerprint of what is there now, or nil when that is no package's folder.
    def digest_of(name)
      Declarative::Package.digest_of(Declarative::Files.read(root.join(name)))
    rescue Brain::Extensions::Refused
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

    # A removed package's folder leaves its place whole, and then goes, once whoever is installing has ended. One that does not go stays
    # listed, off.
    def take_away(name)
      Brain::NativeExtensions.exclusively(LOCK, wait: true) do
        next if Extension.exists?(name:)

        registry.forget(name)
        AutoSync.define
        next unless there?(name)

        gone = arriving.join(SecureRandom.hex(6)).tap(&:mkpath)
        Brain::Updater::Durable.new.rename(root.join(name), gone.join(name))
        sweep
      end
    rescue SystemCallError => error
      Rails.error.report(error, handled: true, context: { extension: name })
    end

    # The process of the jobs reads the packages when it starts, so one installed since is not there for a round yet. Brain starts again
    # for it, when nothing is at work, and once for each: one that a start does not load is on its card, with the reason.
    def catch_up
      return if ENV["BRAIN_CORE_ONLY"] == "1"

      missing = Extension.where(kind: "declarative").where.not(content_digest: nil).pluck(:name, :content_digest)
        .reject { |name, digest| registry.packages[name]&.digest == digest || registry.broken.key?(name) || !there?(name) }.map { it.join("@") }
      return if (missing - asked).empty? || Update.job.running? || Extension::Natives.something_at_work?

      state.write("asked" => missing)
      Brain::NativeExtensions.restart
    end

    private
      def root = Declarative.root
      def registry = Brain::Extensions.registry
      # On the same disk as the packages, and no folder of theirs, which a start reads.
      def arriving = root.dirname.join("#{root.basename}-arriving")
      def state = Update::State.new(Update.directory.join("extensions-restart.json"))
      def asked = Array(state.read["asked"])
      def sweep = (FileUtils.rm_rf(arriving) unless arriving.symlink?)
  end
end
