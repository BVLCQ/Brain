# The temporary copy Brain 2's own program runs on (Q-111 A, spec/09 §3): a folder of the owner's alone in Brain's data folder, which no
# backup copies. It goes as soon as the import matches. One that does not match keeps it, by its name in the report, until he deletes
# it; any other is one a cut left, and goes at the next look (`sweep`).
class Brain2::Import::Copy
  PLACE = "tmp/brain2-copies"
  NAME = /\A[\w.-]+-\h{12}\z/

  class << self
    def make = new(place.join("#{database}-#{SecureRandom.hex(6)}"))

    # The copy the report of the import kept, while it is on the disk. A name that is no copy's is a report somebody altered.
    def kept
      name = Brain2::Import.report&.copy
      new(place.join(name)).then { it if it.there? } if ours? && name.to_s.match?(NAME)
    end

    # Whether the folder of the copies is Brain's own. A link in its place, or in its parent's, leads to one that is not.
    def ours? = [ place, place.dirname ].none?(&:symlink?)

    # The import made beside (Backup::Restore::FromImport) is no Brain yet: its copy waits for the one that takes this place, or for
    # the restore that gave it up.
    def sweep
      return if beside? || Backup::Restore.under_way? || Backup::Restore.unsettled? || !ours?

      # The lock first: what a comparison keeps is in the report before it lets go.
      ended = all.reject(&:held?)
      # With no importer on there is no report for him to delete it from, so nothing is kept.
      stays = kept&.name if Brain2::Import.importer
      ended.reject { it.name == stays }.each(&:delete)
      orphans.each(&:delete)
    end

    private
      def all = place.glob("#{database}-*").select { it.basename.to_s.match?(NAME) && it.directory? && !it.symlink? }.map { new(it) }

      # The locks a crash left with no folder. A lock is made before its folder, so one of less than an hour may be being taken now.
      def orphans
        locks = place.glob("#{database}-*.lock").select { it.basename(".lock").to_s.match?(NAME) && !it.symlink? && it.mtime < 1.hour.ago }
        locks.reject { |lock| new(lock.sub_ext("")).then { it.path.exist? || it.held? } }
      end

      # As the import's journals: a database's own, so two parallel tests never share one.
      def database = File.basename(ActiveRecord::Base.connection_db_config.database.to_s)
      def place = home.join(PLACE)

      # A new Brain is made in a folder of which only the database and the files stay, so its copy goes where it will live.
      def home = beside? ? Health::Checks.machine.data_dir.dirname.dirname : Health::Checks.machine.data_dir
      def beside? = Health::Checks.machine.data_dir.basename.to_s.match?(Brain::Updater::Restore::Leftovers::MADE)
  end

  attr_reader :path

  def initialize(path)
    @path = path
  end

  def name = path.basename.to_s
  # Where it is, for him to read: from his home on, when it is there.
  def address = path.to_s.sub(/\A#{Regexp.escape(Dir.home)}(?=\/)/, "~")
  def there? = path.directory? && !path.symlink?

  # Makes the folder and holds it while the block runs. The program that runs in it inherits the lock, so it is held until both ended:
  # one that outlives the block keeps it, and the next look takes what it left.
  def hold
    raise Errno::ELOOP unless self.class.ours?

    path.dirname.mkpath(mode: 0o700)
    File.open(lock, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
      file.flock(File::LOCK_EX)
      path.mkdir(0o700)
      yield file
    end
  ensure
    let_go
  end

  def held?
    lock.open { !it.flock(File::LOCK_SH | File::LOCK_NB) }
  rescue Errno::ENOENT
    false
  end

  # How many files the disk did not let go; the next look tries again.
  def delete
    left = there? ? Backup::Eraser.new(path).call : 0
    let_go if left.zero?
    Rails.logger.warn("import copy: #{left} left") if left.positive?
    left
  end

  private
    def lock = Pathname("#{path}.lock")
    def let_go = (lock.delete if lock.exist? && !held?)
end
