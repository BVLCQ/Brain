require_relative "brain2_folder"
require_relative "brain2_machine"
require_relative "empty_brain"

# An installed Brain that imported the bakery's Brain 2, on a scratch computer where that Brain 2 runs by itself (P9-03a): its services,
# its line of the crontab and its screen. No tool of this computer is run and no home but the scratch one is read.
module Switching
  extend ActiveSupport::Concern

  # What a power cut or a kill does to a job: no rescue of its own sees it.
  class Cut < Exception; end # rubocop:disable Lint/InheritException

  included do
    include Brain2Folder, EmptyBrain, DiskFixtures, BackupWorkspace, ActiveJob::TestHelper

    setup do
      empty_the_brain
      acting_as(:owner) { Extension.turn_on("brain2_import") }
      @brain2 = write_bakery(@workspace.join("padaria")).tap { it.join("brain").write("#!/usr/bin/env python3\n") }
      @health_machine.installed = true
      acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
      install_brain2
      @seams = [ Brain2::Computer.runner, Brain2::Computer.pause, Brain2::Computer.program ]
      Brain2::Computer.pause, Brain2::Computer.program = ->(_) { }, ->(_) { true }
    end

    teardown { Brain2::Computer.runner, Brain2::Computer.pause, Brain2::Computer.program = @seams }
  end

  # A scratch computer as it was on the day of the import; `crontab` what his says.
  def install_brain2(crontab: nil)
    FileUtils.rm_rf([ *%w[ Library System Applications .local/bin ].map { File.join(@harness_machine.root, it) }, @health_machine.data_dir.join("start-link"), @health_machine.data_dir.join(Brain2::Aside::PLACE) ])
    @machine = FakeBrain2Machine.new(home: @harness_machine.root, brain2: @brain2)
    @machine.install_all
    @machine.install_names
    @machine.crontab = crontab || "MAILTO=\"\"\n#{@machine.line}\n0 7 * * * /bin/date\n"
    Brain2::Computer.runner = @machine
    @before = @machine.picture
  end

  def on_a_mac(&) = Brain::Platform.as("apple_silicon", &)

  def import_brain2
    acting_as(:owner) { Brain2::Import.look(@brain2.to_s).then { Brain2::Import.start(**it.symbolize_keys) } }.tap(&:execute_now)
  end

  def switch!(run = start_switch) = run.tap { |job| on_a_mac { job.execute_now } }.reload
  def go_back!(run = start_back) = switch!(run)
  def start_switch = on_a_mac { acting_as(:owner) { Brain2::Switch.start(Brain2::Switch.plan) } }
  def start_back = on_a_mac { acting_as(:owner) { Brain2::Switch.start_back(Brain2::Switch.way_back) } }
  # All of it is read on that Mac: what the page reads later would be asked of the system that runs the tests, where a Linux has no such icon.
  def standing
    on_a_mac do
      Brain2::Switch::Standing.new.tap { [ it.state, it.away, it.on, it.agents, it.names, it.names_owed, it.memory ] unless it.aside.nil? || it.state == "unread" }
    end
  end

  # The memory given by an extension that is not Brain's own, `soro`, of this provider. Answers the registry to put back.
  def use_memory_of(provider)
    official = Brain::Extensions.registry
    turn_off "hindsight" if Brain::Extensions.on?("hindsight")
    registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
    manifest = Brain::Extensions::Manifest.parse("name" => "soro", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "capabilities" => [ "memory.recall" ])
    Brain::Extensions::Points.new(registry, registry.add(manifest)).memory_provider(:soro, provider:)
    Extension.create!(name: "soro", version: "1.0.0", enabled: true)
    official.tap { Brain::Extensions.registry = registry }
  end

  # A run of the kind waiting in the queue, as far as anybody can tell.
  def queue(kind)
    run = Run.create!(kind:, status: Run::STATUSES[:queued], presence: "owner", actor_kind: "owner", arguments: {})
    yield
  ensure
    run&.delete
  end

  # The job cut right before each command of the system and each file that goes in or out, one cut each time, on a computer made anew. `only`
  # says which files, and then no command.
  def each_cut(start, fresh: -> { }, only: nil, at_least: only ? 8 : 10)
    moves = nil
    (0..).each do |at|
      install_brain2
      fresh.call
      run = start.call.tap { skip_the_copy(it) if it.arguments["backup"].nil? }
      count = -1
      # From there on nothing more happens: a kill runs no `ensure`.
      cut = ->(*paths) { raise Switching::Cut if (only.nil? || only.call(*paths)) && (count += 1) >= at }
      # A cut before a mere look at an icon is the one before the next move.
      @machine.before = -> { cut.call unless @machine.calls.last.first == "plutil" } unless only
      { File => %i[ rename delete unlink ], Dir => %i[ rmdir ] }.each { |on, moves_of| moves_of.each { arm on, it, cut } }
      begin
        switch!(run)
        moves = at
      rescue Switching::Cut
        nil
      end
      DiskFixtures::Seam::HOOKS.clear
      @machine.before = nil
      # What is left once the run is over is its lock's file.
      break moves ||= at if run.reload.succeeded?

      assert_predicate run, :interrupted?
      yield run, "cut #{at}"
    end
    assert_operator moves, :>=, at_least, "there were moves to cut"
  end

  # The seam answers one call; this one arms itself again.
  def arm(on, move, cut) = just_before(on, move) { |*paths| arm(on, move, cut); cut.call(*paths) }

  def skip_the_copy(run)
    made = Run.create!(kind: Backup::KIND, status: Run::STATUSES[:succeeded], presence: "owner", actor_kind: "owner", arguments: {})
    run.update!(arguments: run.arguments.merge("backup" => made.id))
  end
end
