# A folder of the owner's for a drop's tests (P3-12): synthetic files only, outside the checkout, which a drop refuses as
# Brain's own, and outside the home's hidden folders, where a machine may keep its TMPDIR. Its path is the real one, as a
# drop shows it (macOS's /tmp is /private/tmp).
module DropFixtures
  include DiskFixtures

  def after_teardown
    super
  ensure
    @drop_folders&.each { |folder| system("chmod", "-RP", "u+rwx", folder.to_s, err: File::NULL) && FileUtils.rm_rf(folder) }
  end

  def drop_folder
    Pathname(File.realpath(Dir.mktmpdir("brain-drop-", "/tmp"))).tap { (@drop_folders ||= []) << it }
  end

  # A file of it, made with its folders.
  def drop_file(path, text = "conteúdo de #{File.basename(path)}", mode: nil)
    Pathname(path).tap do |file|
      file.dirname.mkpath
      file.write(text)
      file.chmod(mode) if mode
    end
  end

  def drop(*paths, move: false, as: :owner)
    acting_as(as) { Original.drop(paths: paths.map(&:to_s), move:) }
  end

  def captured_event(drop)
    drop.captured.sole.original.events.find_by!(action: "original_captured")
  end

  # The disks of the drop's files as another machine would have them, since no test mounts one: a stick whose format gives
  # a file one name only (exFAT, FAT), or, once a move ended, another disk in the place. The rest of it is the real one.
  module Disks
    mattr_accessor :other, :one_name

    def of(path) = other || super
    def links?(file) = one_name ? false : super
  end

  STICK = { mount: "/Volumes/PENDRIVE", born: 1 }.freeze

  def on_a_stick
    disks { Disks.other, Disks.one_name = Original::Volume.new(**STICK), true }
    yield
  ensure
    disks { Disks.other, Disks.one_name = nil, nil }
  end

  def with_another_disk_in_the_place
    disks { Disks.other = Original::Volume.new(mount: "/Volumes/OUTRO", born: 2) }
    yield
  ensure
    disks { Disks.other = nil }
  end

  def disks
    Original::Volume.singleton_class.prepend(Disks) unless Original::Volume.singleton_class.include?(Disks)
    yield
  end

  # A database SQLite has open, which Brain takes for its own while the block runs. It is on the drop's disk, since a hard
  # link cannot reach from there to the checkout's when /tmp is another (as in CI); and a folder in the checkout will not
  # do, because a drop refuses all of it by its place, link or no link.
  def with_live_database
    database = drop_folder.join("brain.sqlite3")
    connection = SQLite3::Database.new(database.to_s)
    connection.execute_batch("PRAGMA journal_mode = WAL; CREATE TABLE receitas (nome TEXT); INSERT INTO receitas VALUES ('pão');")
    databases = Health::Machine.instance_method(:databases)
    Health::Machine.define_method(:databases) { { "primary" => database } }

    yield database
  ensure
    Health::Machine.define_method(:databases, databases) if databases
    connection&.close
  end

  # Every path opened as a file while a block runs: File.open, File.new, Pathname#open and Digest's `file` all come through
  # File#initialize, and the reads of a whole file through these two.
  module Opened
    mattr_accessor :paths

    def self.during
      self.paths = []
      yield
      paths
    ensure
      self.paths = nil
    end

    module Files
      def initialize(path, ...)
        Opened.paths&.push(path.to_s)
        super
      end
    end

    module Reads
      %i[ read binread ].each do |name|
        define_method(name) do |path, *args, **options|
          Opened.paths&.push(path.to_s)
          super(path, *args, **options)
        end
      end
    end
    File.prepend(Files)
    File.singleton_class.prepend(Reads)
  end

  def opened_paths(&)
    Opened.during(&)
  end
end
