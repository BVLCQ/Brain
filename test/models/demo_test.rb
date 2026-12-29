require "test_helper"
require_relative "../support/demo_fixtures"

# The owner's Brain's half of "Ver a demo" (P-17): one demo at a time, opened by him alone and read from its own folder. No
# supervisor starts here: the spawner notes what it was told, and keeps the folder's lock as the supervisor would.
class DemoTest < ActiveSupport::TestCase
  include DemoFixtures
  include DiskFixtures

  setup do
    @health_machine.remove
    @health_machine.data_dir = @owner
    @base_before, @spawner, @availability = Demo.base, Demo.spawner, Demo.availability
    base, @spawned, @locks = @base, [], []
    Demo.base = -> { base }
    Demo.availability = -> { true }
    Demo.spawner = ->(argv, **told) { @spawned << [ argv, told ]; @locks << told[:lock].dup if told[:lock] }
  end

  teardown do
    @locks.each(&:close)
    Demo.base, Demo.spawner, Demo.availability = @base_before, @spawner, @availability
    Rails.configuration.x.demo = false
  end

  test "starts one supervisor for a new folder, with that folder's lock and nothing of this process's environment" do
    demo = as_owner { Demo.open }
    folder = demo_folders.sole
    argv, told = @spawned.sole

    assert_equal [ "preparing", nil, true ], [ demo.state, demo.step, folder.proven? ]
    assert_equal [ RbConfig.ruby, Rails.root.join("bin/brain-demo").to_s, "supervise", folder.path.to_s ], argv
    assert_equal Brain::Demo::Environment.supervisor(folder), told[:env]
    assert_equal folder.log, told[:log]
    assert told[:lock].closed?, "this process keeps no copy: the lock is the supervisor's"
  end

  test "opens one demo for two presses at once" do
    second = nil
    just_before(Dir, :mkdir) do
      second = Thread.new { as_owner { Demo.open } }
      # It waits for the first, or, with nothing to wait for, goes all the way.
      wait_until("the second press") { second.stop? }
      second.join(1)
    end
    as_owner { Demo.open }
    second.join

    assert_equal [ 1, 1 ], [ demo_folders.size, @spawned.size ]
    as_owner { Demo.open }
    assert_equal 1, @spawned.size, "nor for a third, later"
  end

  test "is the owner's alone to open, enter and close" do
    demo = as_owner { Demo.open }
    folder = demo_folders.sole
    folder.say(state: "ready", port: 20_000, ends_at: 1)

    %i[ agent relay unattended system ].each do |who|
      acting_as(who) do
        [ -> { Demo.open }, -> { demo.link }, -> { demo.close } ].each { |act| assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { act.call } }
      end
    end
    assert_equal [ 1, false, false ], [ @spawned.size, folder.asked_to_close?, folder.data.join("launch-code").exist? ]
  end

  test "says where the demo stands from its own folder, whatever became of the Brain that opened it" do
    as_owner { Demo.open }
    folder = demo_folders.sole
    folder.say(state: "preparing", step: "content")
    assert_equal %w[ preparing content ], [ Demo.current.state, Demo.current.step ]

    folder.data.mkpath
    folder.say(state: "ready", port: 20_123, ends_at: Time.utc(2026, 12, 25, 12).to_i)
    assert_equal Time.utc(2026, 12, 25, 12), Demo.current.ends_at
    link = as_owner { Demo.current.link(host: "localhost") }
    assert_match %r{\Ahttp://localhost:20123/session/new\?.*#{folder.data.join("launch-code").read}}, link

    as_owner { Demo.current.close }
    assert folder.asked_to_close?
    assert_equal "closing", Demo.current.state
    assert_nil as_owner { Demo.current.link }

    let_go
    assert_nil Demo.current, "one that died closing is only a leftover"
  end

  test "gives two presses at once one pass, and a new one once it was used" do
    folder = as_owner { Demo.open }.then { demo_folders.sole }
    folder.data.mkpath
    folder.say(state: "ready", port: 20_123, ends_at: 1)
    second = nil
    just_before(File, :rename) do
      second = Thread.new { as_owner { Demo.current.link } }
      wait_until("the second press") { second.stop? }
      second.join(1)
    end

    first = as_owner { Demo.current.link }
    assert_equal first, second.value
    folder.data.join("launch-code").delete
    assert_not_equal first, as_owner { Demo.current.link }
  end

  test "is itself inside a demo, which it can close and not enter, and nothing in a Brain only told it is one" do
    folder = as_owner { Demo.open }.then { demo_folders.sole }
    folder.data.mkpath
    folder.say(state: "ready", port: 20_123, ends_at: 1)
    @owner.dirname.join("open").write("do dono")
    Rails.configuration.x.demo = true
    assert_nil Demo.current, "its data is in no demo's folder"

    @health_machine.data_dir = folder.data
    as_owner do
      assert_raises(Brain::Error::Validation) { Demo.current.link }
      Demo.current.close
    end
    assert_equal [ "closing", "do dono" ], [ Demo.current.state, @owner.dirname.join("open").read ]
  end

  test "tells of a demo that died, whatever it managed to say, until he opens another" do
    demo = as_owner { Demo.open }
    folder = demo_folders.sole
    let_go
    assert_equal [ "failed", nil ], [ demo.state, demo.step ], "it died before its first word"

    { { state: "preparing", step: "database" } => %w[ failed database ], { state: "failed", step: "content" } => %w[ failed content ],
      { state: "ready", port: 20_123, ends_at: 1 } => [ "ended", nil ] }.each do |last, told|
      folder.say(**last)
      assert_equal told, [ Demo.current.state, Demo.current.step ], last
      assert_not Demo.current.running?
    end

    as_owner { Demo.open }
    assert_equal [ "preparing", 2 ], [ Demo.current.state, demo_folders.size ], "a new one, whose supervisor deletes the other"
    folder.delete
    assert_nil demo.state, "and nothing of one whose folder is gone"
  end

  test "closes one that died by having what it left deleted" do
    left = left_folder
    as_owner { Demo.current.close }

    assert_equal "sweep", @spawned.sole.first[2]
    assert_not left.asked_to_close?
  end

  test "looks for leftovers whenever the worker starts, as config/initializers/demo.rb asks" do
    left_folder
    hooks = SolidQueue::Worker.lifecycle_hooks.fetch(:start).select { it.source_location.first.end_with?("config/initializers/demo.rb") }
    hooks.sole.call(nil)

    assert_equal "sweep", @spawned.sole.first[2]
  end

  test "says so in words when there is no room to begin, and leaves no folder half made" do
    [ [ File, :lstat ], [ Process, :detach ] ].each do |object, method|
      just_before(object, method) { raise Errno::ENOSPC }
      Demo.spawner = ->(*, **) { Process.detach(0) }
      error = as_owner { assert_raises(Brain::Error::Validation) { Demo.open } }

      assert_equal I18n.t("demo.refusals.no_room"), error.message
      assert_empty demo_folders.reject(&:proven?)
      assert_empty demo_folders.select(&:held?)
    end
  end

  test "looks for leftovers only when there are some, by a process of its own, and never deletes one itself" do
    left_folder(key: "c" * 12)
    Demo.sweep
    assert_empty @spawned, "another Brain's"

    left = left_folder
    Demo.sweep
    assert_equal [ "sweep", @base.to_s, Brain::Demo::Folder.key(@owner) ], @spawned.sole.first.last(3)
    assert left.path.exist?
  end

  test "opens none where there is no built release, nor inside a demo, which sweeps nothing either" do
    left_folder
    Demo.availability = -> { false }
    as_owner { assert_raises(Brain::Error::Validation) { Demo.open } }
    Demo.availability = -> { true }
    Rails.configuration.x.demo = true
    as_owner { assert_raises(Brain::Error::Validation) { Demo.open } }
    Demo.sweep

    assert_empty @spawned
  end

  test "writes nothing of it in the owner's data: no event, no run, no file" do
    before = picture_of(@owner)

    assert_no_difference -> { Event.count + Run.count + EgressEntry.count } do
      as_owner { Demo.open.close }
    end
    assert_equal before, picture_of(@owner)
  end

  test "tells what it holds that this process ended, however it did, and not before" do
    born, told = @owner.join("born"), @owner.join("told")
    program = [ RbConfig.ruby, "-e", "File.write(ARGV[0], ''); $stdin.read; File.write(ARGV[1], '')", born.to_s, told.to_s ]
    brain = fork do
      @spawner.call(program, env: {}, held: true)
      GC.start
      sleep
    end
    wait_until("the program") { born.exist? }
    sleep 0.5
    assert_not told.exist?
    Process.kill("KILL", brain)
    Process.wait(brain)
    brain = nil
    wait_until("the end") { told.exist? }
  ensure
    # One that failed before that leaves no process behind, which would hold this one's output open.
    Process.kill("KILL", brain) && Process.wait(brain) if brain
  end

  private
    def as_owner(&) = acting_as(:owner, &)
    def let_go = @locks.each(&:close)
end
