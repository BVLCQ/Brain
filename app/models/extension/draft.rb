# A package his agent is making (P7-06d, spec/11 §10, ADR-0030 items 63 to 65): a folder of `<data>/extensions-drafts/`, by the extension's name. The agent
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
  DEEP = 3
  # One on its way out, by a name that is no extension's.
  LEAVING = ".leaving-"

  # What the files that were there `at` that moment say: a package, or why it is none.
  Reading = Data.define(:package, :refusal, :at) do
    def ok? = refusal.nil?
  end

  class << self
    # The last ones that changed, first.
    def all = folder ? names.map { new(it) }.sort_by { [ -it.changed_at.to_r, it.name ] }.first(KEPT) : []

    # How many are there and are not among those.
    def left_out = folder ? [ names.size - KEPT, 0 ].max : 0

    def find(name) = (new(name) if name.is_a?(String) && Declarative.name?(name) && folder && draft?(name))

    # Whether an address is the one of a draft, by its place alone: the one folder of Brain's data that an offer may be read from.
    def holds?(path)
      Declarative.name?(File.basename(path)) && folder.present? && [ place.to_s, folder.to_s ].include?(File.dirname(path))
    end

    # The drafts' folder, where it really is; nil when there is none, or it is a link or another user's. It is his alone, whatever made it.
    def folder
      stat = place&.lstat
      return unless stat&.directory? && stat.uid == Process.uid

      place.chmod(0o700) if stat.mode.anybits?(0o077)
      place.realpath
    rescue SystemCallError
      nil
    end

    # Only he, on the page: an agent writes and validates, and a skill may be what asks it for more.
    def refuse_others
      Demo.refuse_inside
      raise Brain::Error::ForbiddenPresence, I18n.t("extensions.refusals.draft_owner") unless Current.voice == "owner" && Current.via == "ui" && Current.undoing.nil?
    end

    private
      def place = Declarative.root&.then { it.dirname.join("#{it.basename}-#{FOLDER}") }
      def names = folder.each_child(false).lazy.map(&:to_s).select { Declarative.name?(it) && draft?(it) }.first(LOOKED)

      def draft?(name)
        folder.join(name).lstat.directory?
      rescue SystemCallError
        false
      end
  end

  attr_reader :name

  def initialize(name)
    @name = name
  end

  def path = @path ||= self.class.folder.join(name)
  def to_param = name

  # What its files are now, without opening any: another stamp is another reading.
  def stamp = Stamp.of(path)
  def changed_at = Stamp.changed_at(path)

  # The files that are there now, read once and judged as `validate` judges them, by what this Brain has too: a name of another extension's
  # is refused here. Nothing is loaded, and of a file that was being written nothing is said but that.
  def reading
    @reading ||= begin
      before, at = stamp, Current.time
      package, refusal = judge
      before == stamp ? Reading.new(package:, refusal:, at:) : Reading.new(package: nil, refusal: I18n.t("extensions.refusals.draft_changing"), at:)
    end
  end

  # Of the extension of its name: none that came from this very folder (`new`), the one these files are (`installed`), that one with its own copy gone or
  # changed (`broken`, which these files bring back), or the one an earlier state of them is (`changed`, which they update).
  def standing
    @standing ||= if !installed_from_here? then "new"
    elsif !reading.ok? || row.content_digest != reading.package.digest then "changed"
    elsif row.reinstallable?(reading.package.digest, place:) then "broken"
    else "installed"
    end
  end

  def installed_version = row.version

  # Takes it away for good: the files he was shown (`shown`, their stamp), and no others. It leaves its place first, so what is
  # judged is what goes.
  def remove(shown:)
    self.class.refuse_others
    aside = path.dirname.join("#{LEAVING}#{SecureRandom.hex(8)}")
    File.rename(path, aside)
    if Stamp.of(aside) == shown
      path.dirname.glob("#{LEAVING}*").each { FileUtils.remove_entry_secure(it) }
    else
      File.rename(aside, path) unless path.exist?
      Declarative.refuse :draft_moved
    end
  rescue SystemCallError => error
    Rails.error.report(error, handled: true)
    Declarative.refuse :draft_stuck
  end

  private
    def judge
      Extension::Catalog.refuse_listed(name)
      against = installed_from_here? ? Brain::Extensions.registry.without(name) : Brain::Extensions.registry
      own = Original::Drop::Reach.new
      package = Declarative::Package.read(path, reserved: Declarative::Reserved.new(against), barred: ->(stat) { own.own_file?(stat) })
      Declarative::Publishable.judge(package, registry: against, programs: package.files.keys.select { path.join(it).lstat.mode.anybits?(0o111) })
      why = Declarative::Loader.new(against, path.dirname).misfit(package)
      [ package, why ]
    rescue Brain::Extensions::Refused => refused
      [ nil, Declarative.message(refused.message) ]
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
