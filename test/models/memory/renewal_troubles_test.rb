require "test_helper"
require_relative "../../support/renewal_world"

# What stops the way out of a server too old to start (#406) in the middle: Docker off, the machine asleep, Brain ended, at each of its
# steps (RenewalWorld). After each, there is one server, Brain's record and count are that server's, what it said is true, and
# taking the job up again ends well. No real server or Docker: what these tests hold is what Brain asks, keeps and says.
class Memory::RenewalTroublesTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  PINNED = RenewalWorld::PINNED
  OLDER = RenewalWorld::OLDER
  OLD = RenewalWorld::OLD
  STEPS = %w[ lm_studio_start old pull server health bank store recall forget send ].freeze

  setup do
    @world = RenewalWorld.new
    Memory::Runtime.machine = @world.machine
    extensions(:hindsight).update!(enabled: true)
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { @world.models }
    stub_request(:any, RenewalWorld::SERVER).to_rack(@world)
    state.update(port: 8890, image: OLDER, made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    acting_as(:owner) { Memory::Sync.new.run }
    @stored = Memory::Document.count
    assert_equal @stored, @world.held
    @world.old_starts = false
    do_now :memory_repair_recreate
    @world.ups.clear
  end

  teardown do
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(@world.machine.data_dir)
  end

  POINTS = STEPS.product([ :before ]) + %w[ health bank store recall forget send ].product([ :asked ]) + %w[ old server ].product(%i[ written midway created after ])

  %i[ docker_stops sleeps restarts ].product(POINTS).each do |kind, (step, at)|
    test "stays whole and true, and ends well when taken up again: #{kind} #{at} #{step}" do
      run = renew(kind:, step:, at:)
      assert_nil @world.trouble, "it struck"
      assert_true_words run

      @world.docker = true
      acting_as(:owner) { Memory::Sync.new.run }
      look
      assert_whole

      take_up run
      assert_true_words run
      assert_whole
      take_up run if run.failed?
      assert run.succeeded?, words_of(run)
      assert_equal [ PINNED, @stored, {} ], [ @world.container[:image], Memory::Document.count, state.former ]
      assert_whole
      assert_equal @stored, @world.held(OLD), "the old memory is as it was"
    end
  end

  test "names what Reparar does not install, and where it is installed" do
    @world.machine.files.delete(@world.machine.home.join(".lmstudio/bin/lms").to_s)
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(status: 503)
    assert_match(/\AO LM Studio, .* não está instalado neste computador/, step(do_now(:memory_repair), "repair").message)

    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { @world.models }
    @world.container = nil
    assert_match(/\ANão há servidor de memória neste computador/, step(do_now(:memory_repair), "repair").message)
  end

  # Proven in review: Docker stopped in a check, and came back with the new, empty server, while Brain's record said the old one.
  test "says the old version is back only once it is made again, and goes on with the new one when Docker returns" do
    run = renew(kind: :docker_stops, step: "store", at: :asked)
    message = step(run, "store").message
    assert_match "O Brain não conseguiu ver qual servidor ficou no lugar.", message

    @world.docker = true
    assert_equal [ "renewal_unfinished", "recreate" ], diagnosis
    assert_equal [ PINNED, 0, 0 ], [ state.image, Memory::Document.count, @world.held ]
    assert acting_as(:owner) { Memory::Sync.new.run }.held, "nothing is handed to a memory not checked yet"
    assert_equal I18n.t("configurations.memory_setup_jobs.renewal_unfinished"), refusal { Memory::SetupJobs.available! }

    take_up run
    assert run.reload.succeeded?, words_of(run)
    assert_whole
  end

  test "finds the old server still there, taken up again or repaired with no look between, and leaves it as it was" do
    { "the job" => ->(run) { take_up run }, "Reparar" => ->(_) { do_now :memory_repair_recreate } }.each do |who, act|
      run = renew(kind: :restarts, step: "server", at: :written)
      assert_equal [ PINNED, OLDER ], [ state.image, @world.container[:image] ]
      @world.old_starts = true
      @world.ups.clear

      act.call(run)

      assert_empty @world.ups.select { it[:image] == PINNED }, who
      assert_equal [ {}, @stored ], [ state.former, Memory::Document.count ], who
      assert_whole
      assert_true_words run
      acting_as(:owner) { run.reload.cancel }
      @world.old_starts = false
    end
  end

  test "is ended by Reparar too, and from then on nothing goes back" do
    run = renew(kind: :restarts, step: "server", at: :after)
    do_now :memory_repair
    assert_empty state.former
    acting_as(:owner) { Memory::Sync.new.run }
    assert_equal [ @stored, @stored ], [ Memory::Document.count, @world.held ]
    volumes, rows = state.volumes, Memory::Document.ids

    @world.docker = false
    take_up run
    assert_equal I18n.t("memory.runtime.failures.remote_runtime"), step(run, "server").message
    @world.docker = true
    assert_equal [ PINNED, volumes ], [ state.image, state.volumes ]
    assert_whole

    take_up run
    assert run.reload.succeeded?, words_of(run)
    assert_equal rows, Memory::Document.ids, "nothing is sent, nor paid, again"
    assert_whole
  end

  test "does not take another server that answers for the old one" do
    run = acting_as(:owner) { Run.start(:memory_renew) }
    @world.container = { image: PINNED, volume: "brain3-memory-data-20260101000000" }
    acting_as(:owner) { Memory::Renewal.new(run).start }
    assert_equal PINNED, state.image
    assert_whole
  end

  # Compose creates the new container beside the old one: a cut there leaves both. Proven in review: only the first was read.
  test "goes by none of two servers, whichever Docker names first, and Reparar leaves one" do
    old, fresh = { image: OLDER, volume: OLD }, { image: PINNED, volume: nil }
    [ [ :fresh, "the way back was cut" ], [ :old, "the new one was only created" ] ].each do |serving, why|
      run = renew(kind: :restarts, step: "store", at: :before)
      fresh = fresh.merge(volume: @world.container[:volume])
      @world.container, @world.leftover = serving == :fresh ? [ fresh, old ] : [ old, fresh ]
      record = [ state.image, state.volumes, state.former ]

      look
      Memory::Renewal.settle

      assert_equal record, [ state.image, state.volumes, state.former ], why
      assert_equal [ "server_doubled", "recreate" ], diagnosis, why
      assert acting_as(:owner) { Memory::Sync.new.run }.held, why
      acting_as(:owner) { run.cancel }
      assert do_now(:memory_repair).succeeded?, why
      assert_nil @world.leftover
      assert_equal [ fresh, {} ], [ @world.container, state.former ], why
      assert_whole

      start_older_again
    end
  end

  test "makes one of two servers before it checks" do
    run = renew(kind: :restarts, step: "store", at: :before)
    @world.leftover = { image: OLDER, volume: OLD }
    acting_as(:owner) { Memory::Renewal.new(run).check("store") }

    assert_nil @world.leftover, "what is checked is the memory that stays"
    assert_whole
  end

  test "makes one of two servers before it sends" do
    run = renew(kind: :restarts, step: "send", at: :before)
    @world.leftover = { image: OLDER, volume: OLD }
    take_up run

    assert run.succeeded?, words_of(run)
    assert_equal [ nil, {} ], [ @world.leftover, state.former ]
    assert_whole
  end

  test "takes no copy while there are two servers, and does not say that the one that answers is off" do
    @world.old_starts = true
    @world.leftover = { image: PINNED, volume: OLD }

    assert_equal I18n.t("memory.runtime.problems.server_doubled"), refusal { Memory::SetupJobs.reach! }
    assert_equal I18n.t("runs.kinds.memory_update.failures.export_failed", cause: I18n.t("runs.kinds.memory_update.causes.server_doubled")),
      step(do_now(:memory_update), "export").message
    assert_empty @world.ups
  end

  test "keeps the port and the old memory with two servers and the state file lost" do
    @world.leftover = { image: PINNED, volume: "brain3-memory-data-20260101000000" }
    @world.held("brain3-memory-data-20260101000000")
    @world.machine.data_dir.join(Memory::Runtime::State::FILE_NAME).delete
    @world.machine.busy_ports << 8890
    state.update(port: 8890)
    @world.old_starts = true

    assert_equal "server_doubled", diagnosis.first
    Memory::Runtime.new.start_server(recreate: true)

    assert_equal [ [ { image: OLDER, volume: OLD } ], 8890, nil ], [ @world.ups, state.port, @world.leftover ]
  end

  test "settles only the server that is written down" do
    renew(kind: :restarts, step: "store", at: :before)
    @world.container = { image: PINNED, volume: "brain3-memory-data-20260101000000" }

    Memory::Renewal.settle

    assert_equal OLDER, state.former["image"], "the way back stays, for this is not the memory that was checked"
  end

  # A later Brain, which pins another version, finds the change of the one before in the middle: what answers is that one's empty memory.
  test "says that the new memory answers, not that the old one is back, when this Brain pins another version by then" do
    run = renew(kind: :restarts, step: "store", at: :before)
    stub_const(Memory::Runtime::Compose, :PINNED_IMAGE, PINNED.sub(/\h{64}\z/, "c" * 64)) do
      [ -> { take_up run }, -> { run = do_now(:memory_renew) } ].each do |try|
        try.call
        assert_equal I18n.t("runs.kinds.memory_renew.failures.new_came_up"), run.steps.find(&:failed?).message
        assert_equal [ PINNED, 0 ], [ @world.container[:image], Memory::Document.count ]
      end
      acting_as(:owner) { run.cancel }

      assert do_now(:memory_repair).succeeded?
      acting_as(:owner) { Memory::Sync.new.run }
      assert_equal [ {}, @stored ], [ state.former, @world.held ]
      assert acting_as(:owner) { Memory::SetupJobs.available! }
    end
  end

  test "points to what ends the change in the middle, with no server here too" do
    renew(kind: :restarts, step: "server", at: :midway)
    words = [ I18n.t("memory.unfinished"), I18n.t("configurations.memory_setup_jobs.renewal_unfinished"),
      *[ 1, 2 ].map { I18n.t("runs.kinds.memory_sync.results.unfinished", count: it) } ]
    words.each { assert_match(/“Continuar”, no trabalho dela, .*o conserto da memória, em Configurações › Saúde/, it) }

    assert_equal [ "server_missing", "install" ], diagnosis
    assert do_now(Memory::Runtime::Kinds.for_repair("install")).succeeded?

    assert_equal [ PINNED, {} ], [ @world.container[:image], state.former ]
    assert_whole
  end

  test "tells a server that is not the one it wrote down, whatever put it there, and takes no copy from it" do
    fresh = { image: PINNED, volume: "brain3-memory-data-20260101000000" }
    [ fresh, fresh.merge(image: OLDER), { image: PINNED, volume: OLD } ].each do |container|
      @world.container = container
      assert_equal [ "server_strayed", "recreate" ], diagnosis
      @world.old_starts = true
      assert_equal I18n.t("memory.runtime.problems.server_strayed"), refusal { Memory::SetupJobs.reach! }
      run = do_now(:memory_update)
      assert_equal I18n.t("runs.kinds.memory_update.failures.export_failed", cause: I18n.t("runs.kinds.memory_update.causes.server_strayed")),
        step(run, "export").message
      acting_as(:owner) { run.cancel }
      @world.old_starts = false
    end

    @world.old_starts = true
    assert do_now(:memory_repair).succeeded?
    assert_equal [ nil, nil ], diagnosis
    assert_whole
  end

  test "takes no empty copy for a memory Brain says has documents" do
    @world.old_starts = true
    stub_request(:any, RenewalWorld::SERVER).to_rack(FakeHindsight.new)

    %w[ stored failed ].each do |state|
      Memory::Document.update_all(state:)
      run = do_now(:memory_update)
      assert_equal I18n.t("runs.kinds.memory_update.failures.export_failed", cause: I18n.t("runs.kinds.memory_update.causes.empty_copy")), step(run, "export").message
      acting_as(:owner) { run.cancel }
    end
    assert_empty @world.ups
  end

  test "starts on the volumes of the server that is here when the state file is lost" do
    @world.machine.data_dir.join(Memory::Runtime::State::FILE_NAME).delete
    @world.held("brain3-memory-data-20260101000000")
    @world.old_starts = true

    Memory::Runtime.new.start_server(recreate: true)

    assert_equal [ { image: OLDER, volume: OLD } ], @world.ups
  end

  private
    def state = Memory::Runtime.new.state

    # The world as the setup leaves it.
    def start_older_again
      @world.container = { image: OLDER, volume: OLD }
      @world.old_starts = true
      state.update(image: OLDER, volumes: nil, former: nil)
      Memory::Document.delete_all
      acting_as(:owner) { Memory::Sync.new.run }
      @world.old_starts = false
      do_now :memory_repair_recreate
      @world.ups.clear
    end

    def diagnosis = Memory::Runtime.new.diagnose.then { [ it.problem, it.repair ] }

    # As its job speaks (Services::WatchJob).
    def look = acting_as(:system) { Services::Watch.run }

    def step(run, key) = run.steps.find_by!(key:)

    def words_of(run) = run.steps.order(:position).map { [ it.key, it.state, it.message ] }.inspect

    def refusal(&) = assert_raises(Brain::Error::Validation) { acting_as(:owner, &) }.message

    def do_now(kind)
      acting_as(:owner) { Run.start(kind) }.tap(&:execute_now).tap(&:reload)
    end

    def renew(kind:, step:, at: :before)
      run = acting_as(:owner) { Run.start(:memory_renew) }
      @world.trouble = { kind:, step:, at: }
      execute run
    end

    def take_up(run)
      acting_as(:owner) { run.reload.interrupted? ? run.resume : run.retry }
      execute run
    end

    def execute(run)
      begin
        run.execute_now
      rescue Interrupt
        # Brain ended there.
      end
      run.reload
    end

    # One server, the one the record names; the count is of what it holds; and this Brain's version never opened the old memory.
    def assert_whole
      volume = state.volumes ? "brain3-memory-data-#{state.volumes}" : OLD
      if @world.leftover && @world.leftover != @world.container
        assert_equal "server_doubled", diagnosis.first
      elsif @world.container
        assert_equal @world.container, { image: state.image, volume: }, "the record is the server's"
      end
      assert_equal @world.held(volume), Memory::Document.where.not(state: "failed").count, "the count is of what it holds"
      assert_not_includes @world.ups, { image: PINNED, volume: OLD }
    end

    def assert_true_words(run)
      words = run.steps.filter_map(&:message).last.to_s
      assert_equal OLDER, @world.container&.dig(:image), words if words.match?(/voltou para a versão antiga|A versão antiga ligou/)
      assert @world.old_starts, words if words.match?(/ligou desta vez/)
    end
end
