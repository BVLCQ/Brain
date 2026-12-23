# A fake installation with today's Brain live (databases in WAL and originals) and another one ready to take its place in
# `restore/staging-<id>/`, for the tests of a restore's switch (Brain::Updater::Restore). A Brain is read as one string, its
# databases' and its files' together, so a mix of two never passes for either. Everything is in a scratch folder.
class RestoreRig
  TODAY, COPY = "today", "copy"
  # What today's files folder also has, that no row names: a drop's drafts in Brain's own corner, a save cut before its file
  # was moved, and one cut after the move and before the row (Original::Shelf). They are today's Brain's, and go and come back
  # with it, never into the restored one.
  LEFT = { ".entrada/0a1b/part" => "half a dro", ".entrada/relatos/0c.json" => "{}", ".entrada/2d3e" => "a whole draft", "2026/12/stray.md" => "no row" }.freeze

  # Counts every flush and rename, calls `at` before each with its number, and keeps what each was. A plain fsync: a kill
  # loses nothing the system holds, and the Mac's full flush would make a thousand kills take minutes.
  class CountingDisk < Brain::Updater::Durable
    attr_reader :at, :count, :done

    def initialize(at: nil)
      super(darwin: false)
      @count, @at, @inside, @done = 0, at, false, []
    end

    %i[ sync dir tree rename ].each do |name|
      define_method(name) do |*args|
        # One of ours calls the others: each counts once, at the outermost.
        next super(*args) if @inside && name != :rename

        @count += 1
        at&.call(@count)
        done << [ name, *args.map { it.respond_to?(:path) ? it.path : it.to_s } ]
        inside { super(*args) }
      end
    end

    private
      def inside
        was, @inside = @inside, true
        yield
      ensure
        @inside = was
      end
  end

  attr_reader :installation, :logged, :job

  def initialize
    @installation = FakeInstallation.new
    @logged = []
    data.join("storage").children.each { set(it, TODAY) }
    write_files(data.join("files"), TODAY)
    @job = open_job
  end

  def data = installation.data_dir
  def restore = data.join("restore")
  def remove = installation.remove
  def open_job(durable: CountingDisk.new) = Brain::Updater::Restore::Job.new(restore, boot: -> { "boot-1" }, durable:)

  # A job waiting for the program, with its new data folder made as the running Brain will make it.
  def prepare(name = COPY, files_from: nil)
    plan = { "version" => "3.0.0", "name" => installation.current_name, "files_from" => files_from, "safety" => "brain-backup-x",
      "by" => { "presence" => "owner", "via" => "ui" } }.compact
    @id = job.start(plan)["id"]
    Brain::Updater::Restore::Job::STEPS.first(4).each { job.step(it, :done) }
    staged.mkpath
    FakeInstallation::DATABASES.each_key { |file| make(staged.join(file), name) }
    write_files(staging.join("files"), name) unless files_from
    File.symlink(data.join("master.key"), staging.join("master.key"))
    self
  end

  def id = @id || job.read["id"]
  def staging = restore.join("staging-#{id}")
  def staged = staging.join("storage")
  def kept = restore.join("kept-#{id}")

  def switch(job: self.job, durable: CountingDisk.new, **options)
    switcher(job:, durable:, **options).call
    job.read
  end

  def switcher(job: self.job, **options)
    clock = 0
    Brain::Updater::Restore::Switcher.new(instance: installation.launcher, job:, service: installation.service, rails: installation.rails,
      up: -> { installation.up? }, served_version: -> { installation.served_version }, log: ->(line) { logged << line }, clock: -> { clock },
      sleeper: ->(seconds) { clock += seconds }, up_timeout: 1, quiet_timeout: 2, **options)
  end

  # What Puma's config does at a start, before any database opens.
  def start(boot: "boot-1", durable: CountingDisk.new)
    Brain::Updater::Restore::Reconciliation.new(data_dir: data, app_dir: installation.app_dir, boot: -> { boot }, durable:, log: ->(line) { logged << line }).call
  end

  # Which Brain a folder holds: its databases' rows and its files, together.
  def brain(root = data)
    databases = FakeInstallation::DATABASES.keys.to_h { [ it, installation.database(it, dir: root.join("storage")) ] }
    files = root.join("files").glob("**/*", File::FNM_DOTMATCH).select(&:file?).sort.to_h { [ it.relative_path_from(root.join("files")).to_s, it.read ] }
    [ databases, files ]
  end

  def whole(name) = [ FakeInstallation::DATABASES.keys.to_h { [ it, name ] }, files_of(name).sort.to_h ]

  # The block in another process, for a death that no `ensure` of this one softens. Answers its status.
  def in_child
    pid = fork do
      yield
    ensure
      Process.exit!(0)
    end
    Process.wait2(pid).last
  end

  private
    # One file both have with other bytes, one each has alone, and what is only today's.
    def files_of(name)
      { "2026/12/ata.md" => "ata of #{name}", "2026/12/only-#{name}.md" => name }.merge(name == TODAY ? LEFT : {})
    end

    def write_files(root, name)
      files_of(name).each { |path, text| root.join(path).tap { it.dirname.mkpath }.write(text) }
    end

    def set(file, name)
      SQLite3::Database.new(file.to_s) do |db|
        db.execute("PRAGMA journal_mode = WAL")
        db.execute("UPDATE rows SET v = ?", [ name ])
      end
    end

    def make(file, name)
      SQLite3::Database.new(file.to_s) do |db|
        db.execute("CREATE TABLE rows (v TEXT)")
        db.execute("INSERT INTO rows (v) VALUES (?)", [ name ])
      end
    end
end
