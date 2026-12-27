# The Brain a restore kept (`<data>/restore/kept-<id>/`), as the way back reads it. Its database is copied by SQLite, so a
# migration never touches the kept one. Its files are not copied: the very folder that was live goes back in the switch, with
# all that was in it, the drafts of a drop that was cut and files no row names included.
#
# Until when it was the owner's Brain, which of the Core's versions it has and which packages there were, is in the note the switch left beside it
# (Swap::NOTE), never in the folder's own date, which moves whenever something in it does. With the note gone it has no date.
class Backup::Restore::FromKept < Backup::Restore::Origin
  attr_reader :folder

  class << self
    def all
      Backup::Restore.directory.glob("kept-*").filter_map { new(it) if whole?(it) }.sort_by { [ it.moment.to_f, it.name ] }.reverse
    end

    def find(name)
      all.find { it.name == name.to_s } or raise Brain::Error::Validation.new(I18n.t("restores.refusals.kept_gone"), field: "name")
    end

    def whole?(folder)
      folder.basename.to_s.match?(Brain::Updater::Restore::Swap::KEPT) &&
        [ folder, *Brain::Updater::Restore::Swap::PLACES.map { folder.join(it) } ].all? { it.directory? && !it.symlink? }
    end
  end

  def initialize(folder)
    @folder = folder
  end

  def name = folder.basename.to_s

  def moment
    Time.iso8601(note["until"].to_s)
  rescue ArgumentError
    nil
  end

  def plan = { "files_from" => name, "at" => local(moment) }

  def check
    refuse :kept_gone unless self.class.whole?(folder) && database.file?

    judge_database(database)
  rescue Backup::Refused, SQLite3::Exception, SystemCallError => error
    refuse :kept_damaged, error.class.name
  end

  def bytes = database.size * DATABASE_ROOM

  def write(storage:, files:, primary:)
    Backup::Source.open(database) { it.execute("VACUUM INTO ?", [ storage.join(primary).to_s ]) }
    storage.join(primary).chmod(0o600)
  end

  # What came to the packages' folder since it was kept: a switch of its own that says on spoke of no such text. The folder does not
  # switch, so there is nothing to write.
  def brought = note["packages"].is_a?(Array) ? Backup::Restore::Packages.here - note["packages"] : []
  def write_packages(_folder, _names) = nil

  private
    def database = folder.join("storage", Backup::Restore::Preparation.primary)
    def core = note["core"]

    def note
      JSON.parse(folder.join(Brain::Updater::Restore::Swap::NOTE).read).then { it.is_a?(Hash) ? it : {} }
    rescue SystemCallError, JSON::ParserError
      {}
    end
end
