require "test_helper"
require_relative "../../support/brain2_folder"
require_relative "../../support/brain2_machine"

# What of a computer is this Brain 2's, and what is another's or his own (P9-03a, Brain2Import::Running).
class Brain2::RunningTest < ActiveSupport::TestCase
  include Brain2Folder

  setup do
    @place = Pathname(Dir.mktmpdir("brain2-running-")).realpath
    @brain2 = write_bakery(@place.join("padaria & forno"))
    @other = write_bakery(@place.join("padaria & forno 2"))
    @machine = FakeBrain2Machine.new(home: @place, brain2: @brain2)
  end

  teardown { FileUtils.rm_rf(@place) }

  test "knows its services by the folder inside them, whatever their names end in" do
    assert_equal [ "com.segundo-cerebro.nightly.padaria-0a1b2c3d.plist", "com.segundo-cerebro.idle.plist" ],
      sort(services: [ service("com.segundo-cerebro.nightly.padaria-0a1b2c3d"), service("com.segundo-cerebro.idle") ])["services"]
  end

  test "leaves another Brain 2's, even one whose name begins as this one's" do
    found = sort(services: [ service("com.segundo-cerebro.nightly", folder: @other) ], crontab: @machine.line(@other) + "\n",
      processes: [ process(1, "/usr/bin/python3 #{@other}/brain serve --port 8787"), process(2, "#{@other}/brain nightly") ])

    assert_equal [ [], [], [], 2, false, false ], found.values_at("services", "lines", "screens", "others", "unsure", "at_work")
  end

  test "names what he wrote himself that runs this folder, and takes nothing of it" do
    mine = { "name" => "com.voce-demo.forno.plist", "text" => "<string>#{@brain2}/brain</string>" }
    unit = { "name" => "forno.service", "text" => "ExecStart=#{@brain2}/brain decide\n" }
    away = { "name" => "outro.service", "text" => "ExecStart=#{@brain2}-antiga/brain\n" }

    found = sort(services: [ mine, unit, away ])
    assert_equal [ [], %w[ com.voce-demo.forno.plist forno.service ] ], found.values_at("services", "mentions")
  end

  test "says which of Brain 2's services do not say whose they are" do
    [ nil, "bplist00\xD1\x01".b, "<plist></plist>" ].each do |text|
      found = sort(services: [ { "name" => "com.segundo-cerebro.decider.plist", "text" => text } ])
      assert_equal [ [], %w[ com.segundo-cerebro.decider.plist ] ], found.values_at("services", "unread")
    end
  end

  test "takes its own lines of the crontab, whole, and none that is a comment or has no mark" do
    ours, hand = @machine.line, "0 7 * * * cd #{@brain2} && ./brain digest"
    found = sort(crontab: "#{hand}\n#{ours}\n# #{ours}\n0 1 * * * /bin/true\n")

    assert_equal [ "#{ours}\n" ], found["lines"]
  end

  test "finds the screen by the folder in its command, and says when a command does not tell" do
    assert_equal [ 7 ], sort(processes: [ process(7, "/usr/bin/python3 #{@brain2}/brain serve --port 8787"), process(8, "vim brain serve") ])["screens"]
    assert_equal [ 9 ], sort(processes: [ process(9, "#{@brain2}/brain serve") ])["screens"]
    [ "./brain serve", "python3 -B brain serve --port 8787", "/lugar/nenhum/brain serve" ].each do |command|
      found = sort(processes: [ process(7, command) ])
      assert_equal [ [], true ], found.values_at("screens", "unsure"), command
    end
  end

  test "says when a round of it is at work, a short command included" do
    assert sort(processes: [ process(7, "python3 #{@brain2}/brain nightly") ])["at_work"]
    assert sort(processes: [ process(7, "/usr/bin/python3 ./brain nightly") ])["at_work"]
    assert_not sort(processes: [ process(7, "claude -p leia o brain nightly") ])["at_work"]
  end

  test "changes nothing in the folder" do
    before = picture_of(@brain2)
    sort(services: [ service("com.segundo-cerebro.idle") ], crontab: @machine.line)
    assert_equal before, picture_of(@brain2)
  end

  private
    def service(label, folder: @brain2) = { "name" => "#{label}.plist", "text" => @machine.plist(label, folder:) }
    def process(pid, command) = { "pid" => pid, "command" => command }
    def sort(services: [], crontab: "", processes: []) = Brain2Import::Arrival.running(@brain2.to_s, services:, crontab:, processes:)
end
