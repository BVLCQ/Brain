require_relative "demo_fixtures"

# A demo for the pages' tests (P8-04l), with no program started: the spawner notes what it was told (`@spawned`, and `@held`: whether
# that program is told when this Brain ends) and keeps the folder's lock, as
# the supervisor would, and the test says what the supervisor says (`demo_says`). `let_go` is that supervisor's death.
module DemoStandIn
  include DemoFixtures

  def before_setup
    @said_before = [ Demo.base, Demo.spawner, Demo.availability ]
    @spawned, @held, @locks = [], [], []
    super
    base = @base
    Demo.base = -> { base }
    Demo.availability = -> { true }
    Demo.spawner = ->(argv, **told) { @spawned << argv[2]; @held << told.fetch(:held, false); @locks << told[:lock].dup if told[:lock] }
    @health_machine.data_dir = @owner
  end

  def after_teardown
    Rails.configuration.x.demo = false
    let_go
    Demo.base, Demo.spawner, Demo.availability = @said_before
    super
  end

  def let_go = @locks.each { it.close unless it.closed? }

  # A demo that says this of itself, held by its supervisor.
  def demo_says(**status)
    folder = demo_folders.find(&:held?) || acting_as(:owner) { Demo.open }.then { demo_folders.find(&:held?) }
    folder.data.mkpath
    folder.say(**status) if status.any?
    folder
  end

  def demo_ready(port: 20_123, ends_at: Time.current + 1.hour) = demo_says(state: "ready", port:, ends_at: ends_at.to_i)

  # This very Brain as the demo in that folder.
  def inside_the_demo(folder = demo_ready)
    @health_machine.data_dir = folder.data
    Rails.configuration.x.demo = true
    folder
  end
end
