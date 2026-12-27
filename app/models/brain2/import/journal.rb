# The files an import is copying, each named here before it is on the disk. A crash rolls the records back and leaves the files,
# which then no record names: this is how Brain knows they are the import's own, and takes them away and nothing else.
class Brain2::Import::Journal
  class << self
    def of(run) = new(folder.join("#{database}-#{run.id}.files"))

    def all = folder.glob("#{database}-*.files").map { new(it) }

    private
      # As the runs' locks (Run::Lock): a database's own, so two checkouts or two parallel tests never share one.
      def database = File.basename(ActiveRecord::Base.connection_db_config.database.to_s)
      def folder = Health::Checks.machine.data_dir.join("tmp/brain2-import")
  end

  def initialize(path)
    @path = Pathname(path)
  end

  # Every file copied in the block is named here first. It goes with the import, whether it ended or was undone; what an earlier
  # try left goes before this one begins.
  def keep
    sweep if @path.exist?
    @path.dirname.mkpath
    File.open(@path, File::WRONLY | File::CREAT | File::APPEND, 0o600) do |file|
      file.flock(File::LOCK_EX)
      Brain2::Writer.journal = ->(key) { file.write("#{key}\n"); file.flush }
      yield
    end
    @path.delete
  rescue StandardError
    sweep
    raise
  ensure
    Brain2::Writer.journal = nil
  end

  # An import under way in another process holds it.
  def held?
    @path.open { !it.flock(File::LOCK_SH | File::LOCK_NB) }
  rescue Errno::ENOENT
    true
  end

  def sweep
    @path.read(encoding: "UTF-8").split("\n").each { ActiveStorage::Blob.service.delete(it) unless ActiveStorage::Blob.exists?(key: it) }
    @path.delete
  rescue SystemCallError => error
    Rails.logger.warn("import sweep: #{error.class}")
  end
end
