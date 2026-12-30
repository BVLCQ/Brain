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
    FileUtils.rm_rf([ File.join(@harness_machine.root, "Library"), @health_machine.data_dir.join(Brain2::Aside::PLACE) ])
    @machine = FakeBrain2Machine.new(home: @harness_machine.root, brain2: @brain2)
    @machine.install_all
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
  def standing = on_a_mac { Brain2::Switch::Standing.new.tap { [ it.state, it.away, it.on ] unless it.aside.nil? || it.state == "unread" } }
end
