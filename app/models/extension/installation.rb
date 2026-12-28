# Installing an extension of the catalog (P7-06, N-04, R2, ADR-0030 items 46 and 47): his act alone, in person, on the very commit and
# fingerprint his dialog showed.
#
# 1. The catalog is read again, the list of the removed first: one it cannot read now installs nothing.
# 2. The files of that commit come (Extension::Commit), and are what the catalog admitted, to the byte, or nothing goes on.
# 3. They are judged as any package is, from the folder they were written in, and say of themselves what the catalog says of them.
# 4. The row, its event and the folder are one step: a rename, last. One cut short leaves the folder with no row, off, and pressing
#    again takes it as it is.
#
# It comes off: turning it on is asked apart (Extension::Activation).
class Extension::Installation
  Declarative = Brain::Extensions::Declarative
  FROM = "catalog"

  def initialize(name, sha:, digest:)
    @name, @sha, @digest = name.to_s, sha, digest
  end

  # Answers the extension.
  def call
    entry = Extension::Catalog.read_now && current_entry
    refuse_installed
    texts = Extension::Commit.new(repo: entry["repo"], sha: @sha, subdir: entry["subdir"]).texts unless left_there?

    Extension::Shelf.alone do
      refuse_installed
      left_there? ? row.install(registry.packages[@name], commit: @sha, from: FROM) : place(entry, texts || refuse(:install_busy))
    end
    row
  end

  private
    def current_entry
      refuse :install_unread if Extension::Catalog.error

      Extension::Catalog.refuse_listed(@name)
      entry = Extension::Catalog.entry(@name) || refuse(:install_unlisted, extension: @name)
      refuse :install_moved unless entry.values_at("sha", "digest") == [ @sha, @digest ]

      entry
    end

    def refuse_installed
      installed = Extension.find_by(name: @name)
      refuse :install_already, extension: @name if installed && (installed.kind != "declarative" || registry.packages.key?(@name) || Extension::Shelf.there?(@name))
      refuse :install_folder_taken, extension: @name if Extension::Shelf.there?(@name) && !left_there?
    end

    # What an install that died after its rename left, or what he put there himself: the same files, loaded and with no row.
    def left_there? = registry.packages[@name]&.digest == @digest && Extension::Shelf.digest_of(@name) == @digest

    def place(entry, texts)
      refuse :install_digest unless Declarative::Package.digest_of(texts) == @digest

      Extension::Shelf.beside(@name, texts) do |folder|
        package = judged(folder, entry)
        Extension.transaction do
          row.install(package, commit: @sha, from: FROM) { Extension::Shelf.put(folder, @name) }
        end
        Extension::Shelf.load(package)
      rescue StandardError
        Extension::Shelf.put_back(folder, @name) unless Extension.exists?(name: @name, content_digest: @digest)
        raise
      end
    end

    def judged(folder, entry)
      package = Declarative::Package.read(folder, reserved: Declarative::Reserved.new(registry))
      refuse :install_digest unless package.digest == @digest
      refuse :install_differs unless Extension::Catalog::Index.says?(entry, package)
      if (why = Declarative::Loader.new(registry, folder.dirname).misfit(package))
        refuse :install_unfit, why:
      end
      package
    end

    def row = @row ||= Extension.find_or_initialize_by(name: @name)
    def registry = Brain::Extensions.registry
    def refuse(reason, **) = Declarative.refuse(reason, **)
end
