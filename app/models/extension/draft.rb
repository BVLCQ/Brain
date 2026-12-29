# A package his agent is making (P7-06d, spec/11 §10, ADR-0030 items 63 to 65 and 75): a folder of `<data>/extensions-drafts/`, by the extension's name. The agent
# writes it with its own tools, where `brain extensions new --draft` put it; Brain reads it and never loads it, and Criar com seu agente shows
# what it reads. What installs one is what installs any folder of his (Extension::Offer).
#
# All of it is a stranger's text. A name is looked for in this one folder and nowhere else, a link is no draft, and nothing is followed. A
# draft is no fact of his, so no row and no event speaks of one: it is there while its folder is.
class Extension::Draft
  Declarative = Brain::Extensions::Declarative

  # `bin/brain` makes the folder and holds an agent to KEPT; it has both by itself, with no Rails (ExtensionKitTest holds them equal).
  FOLDER = "drafts"
  KEPT = 10
  # The most entries looked at of the folder, and of one draft: a package has fewer than 100.
  LOOKED = 200
  # One on its way out: its name and a number of its own, which together are no extension's.
  LEAVING = ".leaving-"
  LEFT = /\A\.leaving-(.+)-\h{16}\z/

  # What the files that were there `at` that moment say: a package, or why it is none.
  Reading = Data.define(:package, :refusal, :at) do
    def ok? = refusal.nil?
  end

  # The last ones that changed, first, how many are there and are not among those, and whether there is a folder that he cannot open.
  Listing = Data.define(:drafts, :left_out, :closed)

  class << self
    # However many there are, together they are looked at as much as the ones that are kept.
    def listing
      return Listing.new(drafts: [], left_out: 0, closed: his.present?) unless folder

      here = names
      looked = [ KEPT * LOOKED / [ here.size, 1 ].max, LOOKED ].min
      Listing.new(drafts: here.map { new(it, looked:) }.sort_by { [ -it.changed_at.to_r, it.name ] }.first(KEPT), left_out: [ here.size - KEPT, 0 ].max, closed: false)
    end

    def all = listing.drafts

    def find(name) = (new(name) if name.is_a?(String) && Declarative.name?(name) && folder && draft?(name))

    # Whether an address is the one of a draft, by its place alone: the one folder of Brain's data that an offer may be read from.
    def holds?(path)
      Declarative.name?(File.basename(path)) && folder.present? && [ place.to_s, folder.to_s ].include?(File.dirname(path))
    end

    # The drafts' folder, where it really is; nil when there is none, it is a link or another user's, or he cannot open it. It is his alone,
    # whatever made it.
    def folder
      return unless stat = his

      place.chmod(0o700) if stat.mode.anybits?(0o077)
      place.realpath if place.readable? && place.executable?
    rescue SystemCallError
      nil
    end

    # What a removal that never ended left, among the drafts again, where he sees it and says whether it goes: nothing is deleted here. What is on
    # its way out now is left alone, and a disk that refuses changes nothing for who asked.
    def bring_back_left
      alone(File::LOCK_NB) { folder.each_child.select { left_as(it) }.each { bring_back(it) } } if folder&.each_child&.any? { left_as(it) }
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
    end

    # One removal at a time, and what a crash left is brought back in none: the folder itself is the lock, which a process that dies lets go.
    def alone(how = 0)
      File.open(folder || raise(Errno::ENOENT)) { |held| yield if held.flock(File::LOCK_EX | how) }
    end

    # The name that what was on its way out is a draft by again: its own, or a free one like it when the agent wrote another meanwhile; nil when it
    # is not there, or will not move.
    def bring_back(aside)
      own = left_as(aside)
      return unless own && aside.lstat.directory?

      [ own, *(2..99).map { |n| "_#{n}".then { own.first(40 - it.size) + it } } ].find do |name|
        to = folder.join(name)
        File.rename(aside, to) unless to.exist? || to.symlink?
      end
    rescue Errno::ENOENT
      nil
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
      nil
    end

    # Only he, on the page: an agent writes and validates, and a skill may be what asks it for more.
    def refuse_others
      Demo.refuse_inside
      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.draft_owner") unless Current.voice == "owner" && Current.via == "ui" && Current.undoing.nil?
    end

    private
      def place = Declarative.root&.then { it.dirname.join("#{it.basename}-#{FOLDER}") }

      # The name a draft had before it was on its way out, for what is.
      def left_as(path) = path.basename.to_s.b[LEFT, 1]&.force_encoding(Encoding::UTF_8)&.then { it if Declarative.name?(it) }

      # The place itself, when it is a folder and his.
      def his
        place&.lstat&.then { it if it.directory? && it.uid == Process.uid }
      rescue SystemCallError
        nil
      end

      def names = folder.each_child(false).lazy.map(&:to_s).select { Declarative.name?(it) && draft?(it) }.first(LOOKED)

      def draft?(name)
        folder.join(name).lstat.directory?
      rescue SystemCallError
        false
      end
  end

  attr_reader :name

  def initialize(name, looked: LOOKED)
    @name, @looked = name, looked
  end

  def path = @path ||= self.class.folder.join(name)
  def to_param = name

  # What its files were when this was first asked, without opening any: another stamp is another reading. `more?` is whether there are files past those.
  def stamp = look.stamp
  def changed_at = look.changed_at
  def more? = look.more

  # The files that are there now, read once and judged as `validate` judges them, by what this Brain has too: a name of another extension's
  # is refused here. Nothing is loaded, and of a file that was being written nothing is said but that.
  def reading
    @reading ||= begin
      before, at = stamp, Current.time
      package, refusal = judge
      before == Stamp.look(path).stamp ? Reading.new(package:, refusal:, at:) : Reading.new(package: nil, refusal: I18n.t("extensions.refusals.draft_changing"), at:)
    end
  end

  # Of the extension of its name: none that came from this very folder (`new`), the one these files are (`installed`), that one with its own copy gone or
  # changed (`broken`, which these files bring back), the one an earlier state of them is (`changed`, which they update), or one that files refused now
  # cannot be told from (`refused`).
  def standing
    @standing ||= if !installed_from_here? then "new"
    elsif reading.package && row.content_digest != reading.package.digest then "changed"
    elsif !reading.ok? then "refused"
    elsif row.reinstallable?(reading.package.digest, place:) then "broken"
    else "installed"
    end
  end

  def installed_version = row.version

  # What it needs that does not ship with Brain, though he has it here: a preview has not.
  def missing
    reading.ok? ? reading.package.manifest.requires.keys.reject { Rails.root.join(Brain::Extensions::OFFICIAL, it).directory? } : []
  end

  # The demo with this draft turned on in it, in a process of its own (Demo): the files the page said were sound (`shown`, their digest), and no others.
  def preview(shown:)
    self.class.refuse_others
    Declarative.refuse :draft_not_sound, why: reading.refusal unless reading.ok?
    Declarative.refuse :draft_preview_moved unless reading.package.digest == shown
    Declarative.refuse :draft_preview_missing, names: missing.to_sentence if missing.any?

    Demo.open(package: reading.package)
  end

  # Takes it away for good: the files he was shown (`shown`, their stamp), and no others. It leaves its place first, so what is judged is what goes, and
  # what does not go comes back to the list, by another name when the agent wrote one of its own there meanwhile. Its preview goes with it.
  def remove(shown:)
    self.class.refuse_others
    aside = path.dirname.join("#{LEAVING}#{name}-#{SecureRandom.hex(8)}")
    self.class.alone do
      File.rename(path, aside)
      Stamp.look(aside).stamp == shown ? FileUtils.remove_entry_secure(aside) : put_back(aside, :draft_moved)
    end
  rescue SystemCallError => error
    Rails.error.report(error, handled: true)
    put_back(aside, :draft_stuck)
  else
    Demo.current&.then { it.close if it.previewed_name == name }
  end

  private
    def look = @look ||= Stamp.look(path, @looked)

    def put_back(aside, why)
      kept = self.class.bring_back(aside)
      kept.in?([ name, nil ]) ? Declarative.refuse(why) : Declarative.refuse(:draft_set_aside, name:, kept:)
    end

    # The package too when what refuses it comes after it was read.
    def judge
      package = nil
      Extension::Catalog.refuse_listed(name)
      against = installed_from_here? ? Brain::Extensions.registry.without(name) : Brain::Extensions.registry
      own = Original::Drop::Reach.new
      package = Declarative::Package.read(path, reserved: Declarative::Reserved.new(against), barred: ->(stat) { own.own_file?(stat) })
      Declarative::Publishable.judge(package, registry: against, programs: package.files.keys.select { path.join(it).lstat.mode.anybits?(0o111) })
      why = Declarative::Loader.new(against, path.dirname).misfit(package)
      [ package, why ]
    rescue Brain::Extensions::Refused => refused
      [ package, Declarative.message(refused.message) ]
    rescue StandardError, SystemStackError => error
      Rails.error.report(error, handled: true)
      [ nil, I18n.t("extensions.refusals.package_failed") ]
    end

    def place = { "from" => "folder", "path" => path.to_s }
    def installed_from_here? = row.present? && row.place == place

    def row
      return @row if defined?(@row)

      @row = Extension.find_by(name:, kind: "declarative")
    end
end
