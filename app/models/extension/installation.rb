# Installing an extension of the catalog (P7-06, N-04, R2, ADR-0030 items 46, 47 and 49): his act alone, in person, on the very entry his
# dialog showed, by the fingerprint of all it said (Extension::Catalog::Index).
#
# 1. The catalog is read again, the list of the removed first: one it cannot read now installs nothing.
# 2. The files of the entry's commit come (Extension::Commit), and are what the catalog admitted, to the byte, or nothing goes on.
# 3. They are judged as any package is, from the folder they were written in, and say of themselves what the entry says of them.
# 4. The row, its event and the folder are one step: a rename, last. One cut short leaves the folder with no row, off, and pressing
#    again takes it as it is.
#
# It comes off: turning it on is asked apart (Extension::Activation). One he has whose folder is gone, or changed, is installed again: its
# switch, its key and its yes to the network stay, and the folder that was there is set aside.
class Extension::Installation
  Declarative = Brain::Extensions::Declarative

  # The names the catalog turned off when it was read, whatever became of the install; and where the folder that was there is now, if one was.
  attr_reader :turned_off, :set_aside
  # What was exported first of the records of one that is updated (Extension::Offer::Replacement).
  def exports = @exports.to_a

  # What the dialog of the catalog's has back: the entry it showed, and what it said is kept under the name.
  def self.shown(entry, kept) = kept ? Digest::SHA256.hexdigest(JSON.generate([ entry, kept.shown ])) : entry

  # `takes_records` is the box he ticks for what another one of the name left (Extension::Kept).
  def initialize(name, shown:, takes_records: false)
    @name, @shown, @takes_records, @turned_off = name.to_s, shown.to_s, takes_records, []
  end

  # Answers the extension.
  def call
    @entry = current_entry
    refuse_installed
    refuse_records_of_another
    keep_records
    texts = fetch unless left_there?

    Extension::Shelf.alone do
      refuse_installed
      refuse_moved
      left_there? ? row.install(told(same_loaded), **pin) : place(texts || refuse(:install_busy))
    end
    row
  end

  # What it reads, as the dialog showed it: the entry is that one, and the package was held to it.
  def reads = @entry["asks"]["reads"].to_a.map { "#{@name}@#{it}" }

  # Whether he had it already, and whether it was as another version.
  def again? = @again
  def update? = false

  private
    # What he was shown, as it stands now.
    def current_entry
      @entry = Extension::Catalog.entry_now(@name) { @turned_off = it }
      refuse_moved
      @entry
    end

    # What he was shown is what there is, the records kept under the name too.
    def refuse_moved
      refuse :install_moved unless self.class.shown(Extension::Catalog::Index.fingerprint(@entry), kept) == @shown
    end

    def refuse_records_of_another
      refuse :install_records if !@takes_records && kept&.then { !it.same_place? }
    end

    def keep_records = nil

    def kept = Extension::Kept.of(@name, pin[:place])

    def fetch = Extension::Commit.new(repo: @entry["repo"], sha: @entry["sha"], subdir: @entry["subdir"]).texts

    # What the row keeps of where it came from.
    def pin = { commit: @entry["sha"], place: Extension::Installable::CATALOG }

    def refuse_installed
      if (installed = Extension.find_by(name: @name))
        refuse :install_already, extension: @name unless installed.reinstallable?(digest, place: pin[:place])
      elsif Extension::Shelf.there?(@name) && !left_there?
        refuse :install_folder_taken, extension: @name
      end
    end

    # What an install that died after its rename left, or what he put there himself: the same files, loaded and with no row.
    def left_there? = row.new_record? && same_loaded && Extension::Shelf.digest_of(@name) == digest

    def place(texts)
      refuse :install_digest unless Declarative::Package.digest_of(texts) == digest

      Extension::Shelf.beside(@name, texts) do |folder|
        package, here, placed = told(same_loaded || judged(folder)), same_loaded, nil
        @again = row.persisted?
        row.install(package, **pin) do |event|
          placed = event.id
          @set_aside = Extension::Shelf.set_aside(@name) if Extension::Shelf.there?(@name)
          Extension::Shelf.put(folder, @name)
        end
        Extension::Shelf.load(package) unless here
        drop_copies digest
      rescue StandardError
        take_back(folder) unless placed && Event.exists?(placed)
        raise
      end
    end

    # Brain's own copies go once the step is done. The one that was set aside is told to him only while it is there, with something of his in it.
    def drop_copies(*digests)
      Extension::Shelf.drop_copies(@name, digests)
      @set_aside = nil unless @set_aside&.exist?
    end

    # As it was before: the folder that came out of its place, and the one that was there in it again.
    def take_back(folder)
      Extension::Shelf.put_back(folder, @name)
      Extension::Shelf.bring_back(@set_aside, @name) if @set_aside
      @set_aside = nil
    end

    def judged(folder)
      package = Declarative::Package.read(folder, reserved: Declarative::Reserved.new(against), known:)
      refuse :install_digest unless package.digest == digest
      if (why = Declarative::Loader.new(against, folder.dirname).misfit(package))
        refuse :install_unfit, why:
      end
      refuse_off(package)
      package
    end

    # One whose switch is on comes back on, loaded or not until now, so what it needs has to be on already: turning it on is asked apart.
    def refuse_off(package)
      return unless Extension.uncached { Extension.exists?(name: @name, enabled: true) }

      off = Brain::Extensions::Resolver.new([ *against.manifests.reject { it.name == @name }, package.manifest ]).chain(@name, on: Extension.on.pluck(:name) - [ @name ]) - [ @name ]
      refuse :update_needs, titles: off.map { against.shown_title(it) }.to_sentence if off.any?
    end

    # The package, when it says of itself all that the entry he was shown says of it.
    def told(package) = Extension::Catalog::Index.says?(@entry, package) ? package : refuse(:install_differs)

    # What it has to hold together with, and whether he has it already.
    def against = registry
    def known = Declarative.known

    def digest = @entry["digest"]
    def same_loaded = registry.packages[@name]&.then { it if it.digest == digest }
    def row = @row ||= Extension.find_or_initialize_by(name: @name)
    def registry = Brain::Extensions.registry
    def refuse(reason, **) = Declarative.refuse(reason, **)
end
