# Stands in for Health::Machine, as FakeLauncherRunner stands in for the launcher's runner: Saúde's checks read this
# instead of the machine, so no test reads this computer's disk, zone or login service. Every value starts in order;
# a test sets the one it breaks.
class FakeHealthMachine
  attr_accessor :data_dir, :data_folder, :data_dir_usual, :installed, :mode, :writable, :free_bytes, :zone_source, :zone_name, :service,
    :service_enables, :log_file, :install_status_file, :login_start, :system_name, :quick_checks, :search_damaged, :search_standing, :start_address
  attr_reader :reindexed, :enabled, :copies, :order

  def initialize(data_dir: Pathname(Dir.mktmpdir("brain-health-")))
    @data_dir = data_dir
    @data_folder = true
    @data_dir_usual = true
    @installed = false
    @mode = 0o700
    @writable = true
    @free_bytes = 40.gigabytes
    @zone_source = :system
    @zone_name = "America/Sao_Paulo"
    @service = :running
    @system_name = "linux"
    @service_enables = true
    @log_file = data_dir.join("log/brain.log")
    @install_status_file = data_dir.join("state/last-install.txt")
    @quick_checks = { "primary" => "ok", "queue" => "ok" }
    @search_damaged = false
    @search_standing = SearchInOrder.new(out: 0, leftovers: 0)
    @reindexed, @enabled, @copies, @order = [], 0, [], []
  end

  # Fixtures are written with no callbacks, so no test's search has them unless it asks for them.
  SearchInOrder = Data.define(:out, :leftovers) do
    def codes(limit) = (1..[ out, limit ].min).map { "TASK-000#{it}" }
  end

  def search_damaged? = search_damaged
  def databases = quick_checks.keys.to_h { [ it, data_dir.join("storage/#{it}.sqlite3") ] }
  def data_folder? = data_folder
  def installed? = installed
  def data_dir_usual? = data_dir_usual
  def storage_location = Brain::StorageLocation.new(data_dir)
  def data_dir_mode = mode
  def data_dir_writable? = writable
  def protect_data_dir = (self.mode, self.writable = 0o700, true)
  def quick_check(name) = quick_checks.fetch(name)
  def reindex(name) = (order << [ :reindex, name ]; reindexed << name).then { quick_checks[name] = "ok" }

  # What the real machine does before a rebuild: a copy of the database's file in the folder, there before the REINDEX.
  def keep_copy(name, folder)
    folder.mkpath
    order << [ :copy, name ]
    copies << name
    folder.join("#{name}.sqlite3").tap { it.write("cópia de #{name}") }.then { [ it.basename.to_s ] }
  end

  def enable_service
    @enabled += 1
    self.service = :running if service_enables
    service_enables
  end

  def remove = FileUtils.rm_rf(data_dir)
end
