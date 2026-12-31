ENV["RAILS_ENV"] ||= "test"
# This computer may have the owner's own Tailscale. The servers a test starts in production inherit this, and never find it (P8-17).
ENV["BRAIN_TAILSCALE"] = "none"
# After a commit git tidies the repository in the background, and its lock came and went under a test that was copying the folder.
ENV.update("GIT_CONFIG_COUNT" => "2", "GIT_CONFIG_KEY_0" => "maintenance.auto", "GIT_CONFIG_VALUE_0" => "false", "GIT_CONFIG_KEY_1" => "gc.auto", "GIT_CONFIG_VALUE_1" => "0")
require_relative "../config/environment"
require "rails/test_help"
require "webmock/minitest"
require "vcr"
require_relative "support/backup_workspace"
require_relative "support/fake_hindsight"
require_relative "support/gate_lines"
require_relative "support/test_extension"
require_relative "support/fake_health_machine"
require_relative "support/route_pages"
require_relative "support/scratch_database"
require_relative "support/sweep_memory_runs"
require_relative "support/text_fit"
require_relative "support/command_fixtures"
require_relative "support/gate_fixtures"
require_relative "support/fake_release"
require_relative "support/restore_rig"
require_relative "support/service_files_rig"
require_relative "support/restoring"
require_relative "support/pdf_reading"
require_relative "support/run_kinds"
require_relative "support/event_actions"
require_relative "support/git_fixtures"
require_relative "support/quick_notes"
require_relative "support/full_memory"
require_relative "support/disk_fixtures"
require_relative "support/drop_fixtures"
require_relative "support/child_brain"
require_relative "support/after_commit_errors"
require_relative "support/catalog_samples"
require_relative "support/command_controls"
require_relative "support/owner_word_matrix"
require_relative "support/bakery_pdf"
require_relative "support/real_service_manager"
require_relative "support/http_timeouts"
require_relative "support/mcp_calls"
require_relative "support/undo_voice"
require_relative "support/ask_panel"
require_relative "support/fake_runtime_machine"
require_relative "support/fake_launcher_runner"
require_relative "support/fake_harness_machine"
require_relative "support/setup_memory"
require_relative "support/native_fixtures"
require_relative "support/extension_matrix"
require_relative "support/export_documents"
require_relative "support/export_fixtures"
require_relative "support/fake_docs"
require_relative "support/fake_calendar"
require_relative "support/fake_drive"
require_relative "support/fake_doc_body"
require_relative "support/fake_one_pagers"
require_relative "support/fake_copies"
require_relative "support/connectors_alone"
require_relative "support/map_export_fixtures"
require_relative "support/goal_folder_fixtures"
require_relative "support/host_names"

# The privacy suite's guard (J-07, spec/06 §1): with every door off and memory `none`, Brain makes zero requests to a
# host outside the machine, so the whole suite does too. A request answers from a WebMock stub or a VCR cassette, or
# goes for real only to loopback outside a cassette (Capybara's server, the browser driver, an app booted on a port);
# anything else raises. Once VCR hooks into WebMock it decides every request, so the rule lives in both. Each test
# starts from the rule again, so a test that loosens it cannot carry the looser rule into the next. Sockets opened by
# hand are outside WebMock's reach; test/static/outbound_only_test.rb keeps them out of the app.
module ZeroEgress
  extend ActiveSupport::Concern

  included do
    setup :refuse_outside_connections
    setup { HostNames.forget }
  end

  def refuse_outside_connections
    WebMock.disable_net_connect!(allow_localhost: true)
    VCR.configuration.allow_http_connections_when_no_cassette = false
  end
end

VCR.configure do |config|
  config.cassette_library_dir = Rails.root.join("test/vcr_cassettes")
  config.hook_into :webmock
  config.allow_http_connections_when_no_cassette = false
  config.ignore_request { |request| VCR.current_cassette.nil? && Outbound::Destination.new(URI(request.uri)).local? }
  config.default_cassette_options = {
    record: :none,
    match_requests_on: %i[method uri body]
  }
end

WebMock.disable_net_connect!(allow_localhost: true)

# Stored files live on disk, outside the transaction each test rolls back. Originals are filed by name under year and
# month folders (P-05), so two workers capturing the same name would write over each other's file, and a test would
# find the files the last one left. Each process gets its own root, and each test starts from the fixtures' files only:
# the year folders are emptied, and a fixture's file a test moved or deleted is put back.
module StoredFiles
  extend ActiveSupport::Concern

  ROOT = Rails.root.join("tmp/storage")

  included do
    setup :restore_stored_files
  end

  def self.isolate
    ActiveStorage::Blob.service.root = ROOT.join(Process.pid.to_s).to_s.tap { FileUtils.rm_rf(it) }
  end

  def self.remove
    FileUtils.rm_rf(ActiveStorage::Blob.service.root)
  end

  # A file a test stored under a random key outlives its blob, which the test's transaction rolled back; it goes too, so
  # Saúde's fix for a missing original never finds another test's copy of its bytes. So does what a test left in Brain's
  # own corner, a hidden folder (Original::Shelf.workroom): a copy, a lock, or a drop's report whose page it never opened,
  # which the app's own sweep keeps while the next test is on a day before the file's.
  def restore_stored_files
    service = ActiveStorage::Blob.service
    FileUtils.rm_rf(Dir.glob(File.join(service.root, "[0-9][0-9][0-9][0-9]")))
    blobs = ActiveStorage::Blob.pluck(:key, :filename)
    stored = blobs.to_set { |key, _| service.path_for(key) }
    Dir.glob(File.join(service.root, "**/*"), File::FNM_DOTMATCH).each { File.delete(it) if File.file?(it) && stored.exclude?(it) }

    blobs.each do |key, filename|
      fixture = Pathname(file_fixture_path).join(filename)
      fixture.open { service.upload(key, it) } if fixture.file? && !key.include?("/") && !service.exist?(key)
    end
  end
end

StoredFiles.isolate
Minitest.after_run { StoredFiles.remove }

# Saúde's checks read a fake machine in every test (Health::Checks.machine), in order until a test breaks a part of it,
# so no test reads this computer's disk, zone or login service, nor its native extensions' folder. The memory runtime's
# machine refuses every command unless a test hands it a FakeRuntimeMachine (RefusingRuntimeMachine). Desinstalar's installed Brain lives in the same scratch
# folder, so no test reaches the owner's home or data folder. Configurações › Agentes works in a fresh home of its own
# (FakeHarnessMachine), never this computer's agents. Capybara's server is a thread of the test process, so the same fakes
# answer its pages.
module HealthMachine
  extend ActiveSupport::Concern

  included do
    setup do
      Health::Checks.machine = @health_machine = FakeHealthMachine.new
      Harness.machine = @harness_machine = FakeHarnessMachine.new
      Memory::Runtime.machine = RefusingRuntimeMachine.new
      # An import runs this computer's Python only where a test hands it one (Brain2Program).
      Brain2::Import::Comparison.pythons = []
      scratch = @health_machine.data_dir
      Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => scratch.to_s }, home: scratch) }
      Uninstall.runner = -> { FakeLauncherRunner.new }
      # Native local extensions (spec/11 §8) live in the same scratch folder, and a restart Brain asks for is counted.
      Brain::NativeExtensions.data_dir = scratch
      @restarts = 0
      Brain::NativeExtensions.restarter = -> { @restarts += 1 }
    end

    teardown do
      @health_machine&.remove
      @harness_machine&.remove
      Harness.machine = Harness::Machine.new
      Health::Checks.machine = Health::Machine.new
      Memory::Runtime.machine = RefusingRuntimeMachine.new
      Uninstall.launcher = -> { Brain::Launcher::Instance.new }
      Uninstall.started = nil
      Brain::NativeExtensions.data_dir = Brain::NativeExtensions.restarter = Brain::NativeExtensions.leaving = nil
    end
  end
end

# A test's rows are rolled back, so there is no commit for a move to flush before it takes a file.
Original::Shelf.durable = DiskFixtures::UncommittedDisk.new

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)
    parallelize_setup { StoredFiles.isolate }
    parallelize_teardown { StoredFiles.remove }

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    include ZeroEgress, StoredFiles, HealthMachine, AfterCommitErrors, ExtensionMatrix

    # The tests of one process share its count of each token's calls, and a sweep makes hundreds in a minute (Paced).
    setup { Paced::STORE.clear }

    # The presences a domain method is tested under (AGENTS.md, Testing): the owner, an agent, an agent relaying the
    # owner's words, an unattended Auto-sync run, and the system's own steps.
    PRESENCE_CASES = {
      owner: { presence: "owner" },
      agent: { presence: "agent", actor_name: "claude-code" },
      relay: { presence: "agent", actor_name: "claude-code", quote: "pode registrar" },
      unattended: { presence: "unattended", actor_name: "auto-sync" },
      system: { presence: "system" }
    }.freeze

    def acting_as(who, &)
      Current.set(**PRESENCE_CASES.fetch(who), &)
    end

    # Every switch of Limites dos agentes on (D-14), extensions' commands included: what a test of what a relay may do needs, where the switch is
    # not what it is about. The row alone, with no act of the owner's. `others` are commands of a test's own, which no catalog lists.
    def let_agents_bring_all(*others)
      preference = Preference.current
      preference.update!(export_defaults: preference.export_defaults.to_h.merge(Preference::AgentLimits::KEY => [ *Autonomy::Limits.all.map(&:key), *others ].index_with(true)))
    end

    # Extensions on or off as they are found, with no act of the owner's: what a test about something else needs.
    def turn_on(*names) = names.each { |name| Extension.find_or_create_by!(name:) { it.version = "1.0.0" }.update!(enabled: true) }
    def turn_off(*names) = Extension.where(name: names).find_each { it.update!(enabled: false) }

    # What an agent's or an unattended run's fact must state; the owner and the system have defaults.
    def provenance_of(who)
      who.in?(%i[ agent unattended ]) ? { prov: "observado", source: "SRC-0001" } : {}
    end

    # A folder shaped like a git clone, as Repositórios checks one (a `.git` folder with its HEAD), in a temporary folder
    # of its own, under the name given.
    def clone_folder(name)
      File.join(Dir.mktmpdir, name).tap do |folder|
        FileUtils.mkdir_p(File.join(folder, ".git"))
        File.write(File.join(folder, ".git", "HEAD"), "ref: refs/heads/main\n")
      end
    end
  end
end

# Brain answers loopback names only (spec/01 §8), so every integration session talks to 127.0.0.1.
class ActionDispatch::IntegrationTest
  # A missing translation says so in the title of its span, or in any attribute it fills. The phrase has a space, which
  # neither base64 alphabet has, so it is looked for in the whole markup.
  MISSING_TRANSLATION = /translation missing/i
  # A value lost in JavaScript or a sum shows "undefined" or "NaN", alone or glued to a unit ("há NaNd"), in exactly that
  # case. They are looked for only where a reader meets them: the rest of the markup holds random values (a script's
  # nonce, the CSRF token) that spell them by chance (issue #212).
  LOST_VALUE = /undefined|NaN/
  # What a page shows besides its text: names, hints and the values a meter, a progress bar or a ring reads out. Never a
  # plain value, which the CSRF token's hidden field has.
  SHOWN_ATTRIBUTES = %w[ //@title //@aria-label //@alt //@placeholder //@aria-valuenow //@aria-valuetext //progress/@value
    //meter/@value ].join(" | ").freeze

  def create_session(app)
    super.tap { it.host! "127.0.0.1" }
  end

  # The page reads as finished: no missing translation anywhere in it, and no undefined or NaN in what it shows, its
  # text and the attributes above, never its scripts, styles or the rest of its markup.
  def assert_no_broken_text(html = response.body, message = nil)
    assert_no_match MISSING_TRANSLATION, html, message

    page = Nokogiri::HTML5(html)
    page.css("script, style").each(&:remove)
    shown = [ page.text, *page.xpath(SHOWN_ATTRIBUTES).map(&:value) ].join("\n")

    assert_no_match LOST_VALUE, shown, message
  end
end

# How many queries a block asks of the database, the schema's and the transactions' own left out: the bound a query
# object (Cockpit, Task::Board, PlanningTree) keeps however many rows there are. A read the query cache answers counts
# too (#240): the cache lives on the test's one connection and carries over from one request to the next, so a request
# that repeats an earlier one's reads would otherwise count none of them, and "0 queries" would not mean that it asked
# nothing. Every count starts with no answer kept in the process, or it would depend on the tests that ran before (P10-04).
module QueryCounting
  def queries_in(&block)
    forget_kept_answers
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end

  # How many rows those queries hand over: what a page reads, which is to follow what it shows and not all there is (P10-04).
  def rows_in(&block)
    forget_kept_answers
    count = 0
    counter = ->(*, payload) { count += payload[:row_count].to_i unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end

  # The likely duplicates and the index of the titles, which outlive a test's transaction.
  def forget_kept_answers
    Task::Similarity.instance_variable_set(:@of_all, nil)
    DuplicatePair::Scan.instance_variable_set(:@last, nil)
  end
end

# The zone the fixtures are read in, pinned as the machine's for a test that renders pages. A request reads the
# machine's zone from ENV["TZ"] (B-14), and Rails resets Current for each one, so a zone given to Current in the test
# never reaches the page. Capybara's server is a thread of the test process and shares its ENV, so one pin covers the
# test and the app alike. A day or a clock time on a page is then the fixtures' wherever the suite runs: the PR's CI
# is in Etc/GMT+3 and GitHub's macOS job in UTC too, and they agree on a Monday only by luck (issue #214).
module MachineZone
  extend ActiveSupport::Concern

  ZONE = "America/Sao_Paulo"

  included do
    setup do
      @machine_zone, ENV["TZ"] = ENV["TZ"], ZONE
      Current.reset
    end

    # A setup that never ran leaves the zone the suite runs in (CI's TZ=Etc/GMT+3, say) as it was.
    teardown do
      ENV["TZ"] = @machine_zone if defined?(@machine_zone)
      Current.reset
    end
  end
end

# The task fixtures are read on Monday 14 December 2026, in the zone set below (test/fixtures/tasks.yml).
module TaskTestHelper
  extend ActiveSupport::Concern

  included do
    setup do
      Current.zone = ActiveSupport::TimeZone[MachineZone::ZONE]
      travel_to Time.utc(2026, 12, 14, 15)
    end
  end
end
