require "openssl"
require "rubygems/package"
require "zlib"

# A Brain release as the release workflow publishes it (spec/08 §2 step 3), built in the test: one tarball with one
# top-level folder, a `bin/rails` that is a small Ruby script standing in for Rails (it migrates the databases by
# adding a row to each, and answers `brain:update:health`), and the release's SHA256SUMS, signed or not. A release is broken by
# naming how: its migration fails after writing, its Core health fails, or it never answers /up. `key` and `papers` are the
# public key and the papers of passage it ships, for the release after it.
#
# Nothing here is the owner's: every folder is a scratch one, and no request leaves the process.
class FakeRelease
  attr_reader :version, :platform

  def initialize(version, platform: Update.platform, ruby: RUBY_VERSION, breaks: nil, changelog: nil, key: nil, papers: "")
    @version, @platform, @ruby, @breaks, @changelog, @key, @papers = version, platform, ruby, breaks, changelog, key, papers
  end

  def name = "brain-#{version}-#{platform}"
  def tarball_name = "#{name}.tar.gz"

  def files
    {
      "bin/rails" => [ rails_script, 0o755 ],
      "bin/brain-updater" => [ "#!/usr/bin/env ruby\n", 0o755 ],
      "mise.toml" => [ "[tools]\nruby = \"#{@ruby}\"\n", 0o644 ],
      "lib/brain/constants.rb" => [ "module Brain\n  module Constants\n    VERSION = \"#{version}\"\n  end\nend\n", 0o644 ],
      ".marks" => [ @breaks.to_s, 0o644 ],
      Brain::Updater::Passages::KEY_FILE => ([ @key.public_to_pem, 0o644 ] if @key),
      Brain::Updater::Passages::FILE => ([ @papers, 0o644 ] if @papers.present?)
    }.compact
  end

  # gzip stamps its header with a time; a fixed one keeps the bytes, and so the checksum, the same however often the
  # tarball is built, on either side of a second (#279).
  GZIP_MTIME = Time.utc(2026, 1, 1)

  # The tarball's bytes. `extra` are more entries, [path, content, :directory or { link: target }], to exercise what a package may carry.
  def tarball(extra: [], drop: [])
    io = StringIO.new
    Zlib::GzipWriter.wrap(io) do |gz|
      gz.mtime = GZIP_MTIME
      Gem::Package::TarWriter.new(gz) do |tar|
        tar.mkdir(name, 0o755)
        files.except(*drop).each { |path, (content, mode)| tar.add_file_simple("#{name}/#{path}", mode, content.bytesize) { it.write(content) } }
        extra.each do |path, content|
          if content == :directory
            tar.mkdir(path, 0o755)
          elsif content.is_a?(Hash)
            tar.add_symlink(path, content.fetch(:link), 0o777)
          else
            tar.add_file_simple(path, 0o644, content.bytesize) { it.write(content) }
          end
        end
      end
    end
    io.string
  end

  def sha256(bytes = tarball) = Digest::SHA256.hexdigest(bytes)

  # SHA256SUMS for this release's tarball (and a CHANGELOG.md when it has one), as `shasum -a 256 -c` reads it.
  def sums(bytes = tarball)
    lines = [ "#{sha256(bytes)}  #{tarball_name}\n" ]
    lines << "#{Digest::SHA256.hexdigest(@changelog)}  CHANGELOG.md\n" if @changelog
    lines.join
  end

  attr_reader :changelog

  private
    # A Brain's `bin/rails`: `db:prepare` migrates (it appends to every database file, and fails after that when the release
    # breaks its migration), `brain:update:health` judges the Core.
    def rails_script
      <<~RUBY
        #!/usr/bin/env ruby
        marks = File.read(File.join(__dir__, "..", ".marks")).split
        case ARGV.first
        when "db:prepare"
          require "sqlite3"
          Dir[File.join(ENV.fetch("BRAIN_DATA_DIR"), "storage", "*.sqlite3")].each do |file|
            SQLite3::Database.new(file) do |db|
              db.execute("PRAGMA journal_mode=WAL")
              db.execute("INSERT INTO rows (v) VALUES (?)", ["migrated-by-#{version}"])
            end
          end
          exit(marks.include?("migration") ? 1 : 0)
        when "brain:update:health"
          exit(marks.include?("health") ? 1 : 0)
        else
          exit 2
        end
      RUBY
    end
end

# The Brain an update runs on: a data folder with its databases, an app folder with `versions/` and `current` at the
# release that runs now, and the service and /up answering as that release says. Tests stand it up in a scratch folder.
# One judged against this tree's own version is given it as `current`, and the release after it is a 3.99, later than any
# this tree will be: a literal next version breaks on the day it is out.
class FakeInstallation
  attr_reader :root, :data_dir, :app_dir, :service, :log

  DATABASES = { "primary.sqlite3" => "primary rows", "queue.sqlite3" => "queue rows" }.freeze

  def initialize(current: FakeRelease.new("3.0.0"))
    @root = Pathname(Dir.mktmpdir("brain-update-"))
    @data_dir = root.join("data").tap(&:mkpath)
    @app_dir = root.join("app").tap(&:mkpath)
    @log = []
    install(current)
    DATABASES.each do |name, content|
      data_dir.join("storage").mkpath
      SQLite3::Database.new(data_dir.join("storage", name).to_s) do |db|
        db.execute("CREATE TABLE rows (v TEXT)")
        db.execute("INSERT INTO rows (v) VALUES (?)", [ content ])
      end
    end
    @service = Service.new(self)
  end

  def install(release)
    app_dir.join("versions").mkpath
    app_dir.join("versions", release.name).mkpath
    release.files.each do |path, (content, mode)|
      file = app_dir.join("versions", release.name, path)
      file.dirname.mkpath
      file.write(content)
      file.chmod(mode)
    end
    app_dir.join("versions", release.name, ".brain-sha256").write("#{release.sha256}\n")
    File.symlink("versions/#{release.name}", app_dir.join("current")) unless app_dir.join("current").symlink?
  end

  def launcher = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => data_dir.to_s, "BRAIN_APP_DIR" => app_dir.to_s }, home: root)

  def current_name = File.basename(File.readlink(app_dir.join("current")))
  # The rows of one database, joined: what it holds, whole or migrated, as one string a test can compare.
  def database(name = "primary.sqlite3", dir: data_dir.join("storage"))
    db = SQLite3::Database.new(dir.join(name).to_s, readonly: true)
    db.execute("SELECT v FROM rows ORDER BY rowid").flatten.join("|")
  ensure
    db&.close
  end

  # The bytes of every live database file, to prove a migration never touched them.
  def live_bytes = data_dir.join("storage").children.sort.to_h { [ it.basename.to_s, it.binread ] }

  # What /up says: the release `current` names answers unless it is marked to never answer.
  def up?
    service.running && !app_dir.join("versions", service.release, ".marks").read.split.include?("boot")
  end

  # The version the Brain that answers says it is: the release the service was last started on, not what `current` names now.
  def served_version
    return nil unless up?

    app_dir.join("versions", service.release, "lib/brain/constants.rb").read[/VERSION = "([^"]+)"/, 1]
  end

  def rails
    data = data_dir
    lambda do |release, *args, timeout: 120, env: {}|
      Brain::Launcher::Runner.new.run(RbConfig.ruby, "bin/rails", *args, chdir: release, timeout:,
        env: { "BRAIN_DATA_DIR" => data.to_s, "PATH" => ENV.fetch("PATH"), "GEM_HOME" => Gem.dir, "GEM_PATH" => Gem.path.join(":") }.merge(env), unsetenv_others: true)
    end
  end

  def remove = FileUtils.rm_rf(root)

  # The login service as the updater drives it: stop and start answer, and are written down in the order they happen.
  class Service
    attr_accessor :running, :stops, :starts, :unreadable
    attr_reader :installation, :release

    def initialize(installation)
      @installation, @running, @stops, @starts = installation, true, true, true
      @release = installation.current_name
    end

    def stop(**)
      installation.log << [ :stop, installation.current_name ]
      self.running = false if stops
      stops
    end

    def start
      installation.log << [ :start, installation.current_name ]
      return true if running

      @release = installation.current_name
      self.running = true if starts
      starts
    end

    # A real restart: whatever runs is stopped, and the release `current` names now is the one that comes up.
    def restart
      self.running = false
      start
    end

    def unreadable? = unreadable

    def environment = {}
  end
end
