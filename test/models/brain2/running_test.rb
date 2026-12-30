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
    [ @brain2, @other ].each { it.join("brain").write("#!/usr/bin/env python3\n") }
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

  test "knows a program started through a link by where the link leads" do
    mine, theirs, broken = %w[ mine theirs broken ].map { @place.join(it).tap(&:mkpath).join("brain") }
    File.symlink(@brain2.join("brain"), mine)
    File.symlink(@other.join("brain"), theirs)
    File.symlink(@place.join("nada/brain"), broken)

    assert_equal [ [ 7 ], false ], sort(processes: [ process(7, "/opt/homebrew/bin/python3 #{mine} serve") ]).values_at("screens", "unsure")
    assert sort(processes: [ process(7, "python3 #{mine} nightly") ])["at_work"]
    assert_equal [ [], false, false ], sort(processes: [ process(7, "python3 #{theirs} serve"), process(8, "#{theirs} nightly") ]).values_at("screens", "unsure", "at_work")
    assert_equal [ [], true ], sort(processes: [ process(7, "python3 #{broken} serve") ]).values_at("screens", "unsure")
  end

  test "a program that is in no Brain 2's folder, or by a short address, is nobody's for sure" do
    wrapper = @place.join("bin").tap(&:mkpath).join("brain").tap { it.write("#!/bin/sh\n") }
    [ "#{wrapper} serve", "python3 #{wrapper} serve", "python3 padaria/brain serve", "../padaria/brain serve" ].each do |command|
      assert_equal [ [], true ], sort(processes: [ process(7, command) ]).values_at("screens", "unsure"), command
    end
    assert_not sort(processes: [ process(7, "vim padaria/brain serve") ])["unsure"]
  end

  test "a marked line that does not say its folder plainly is not called another's" do
    mark = "./brain nightly # segundo-cerebro nightly"
    link = @place.join("atalho").tap { File.symlink(@brain2, it) }
    { "cd ~/padaria && #{mark}" => :untold, "cd '#{@brain2}' && #{mark}" => :untold, "cd #{@brain2}; #{mark}" => :untold, "cd padaria && #{mark}" => :untold, "cd /lugar/nenhum && #{mark}" => :untold,
      "cd #{link} && #{mark}" => :lines, "cd #{@brain2}/ && #{mark}" => :lines, "cd #{@other} && #{mark}" => :others }.each do |command, whose|
      found = sort(crontab: "0 9 * * * #{command}\n")
      told = { lines: found["lines"].any?, untold: found["untold"].any?, others: found["others"].positive? }
      assert_equal [ whose ], told.select { |_, there| there }.keys, command
    end
  end

  test "names a line of his own that cites the folder, and takes nothing of it" do
    hand = "0 7 * * * cd #{@brain2} && ./brain digest"
    found = sort(crontab: "#{hand}\n0 8 * * * cd #{@brain2}-antiga && ./brain digest\n# #{hand}\n")
    assert_equal [ [ hand ], [], [] ], found.values_at("cites", "lines", "untold")
  end

  test "another Brain 2's service that names a part of its folder is another's" do
    text = ->(folder) { "<plist><array><string>/bin/bash</string><string>#{CGI.escapeHTML(folder.to_s)}/services/watchdog.sh</string></array></plist>" }
    found = sort(services: [ { "name" => "com.segundo-cerebro.watchdog.plist", "text" => text.(@other) } ])
    assert_equal [ [], [], 1 ], found.values_at("services", "unread", "others")
    found = sort(services: [ { "name" => "com.segundo-cerebro.watchdog.plist", "text" => text.(@brain2) } ])
    assert_equal [ %w[ com.segundo-cerebro.watchdog.plist ], [], 0 ], found.values_at("services", "unread", "others")
    found = sort(services: [ { "name" => "com.segundo-cerebro.watchdog.plist", "text" => text.(@place) } ])
    assert_equal [ [], %w[ com.segundo-cerebro.watchdog.plist ] ], found.values_at("services", "unread")
  end

  test "an agent's server is its own by the folder it is for, and never by its name alone" do
    link = @place.join("brain").tap { File.symlink(@brain2.join("brain"), it) }
    mine = ->(command, args = [ "mcp" ], home = nil) { Brain2Import::Arrival.registered?(@brain2.to_s, command:, args:, home:) { |path| Brain2::Computer.new.real(path) } }

    [ [ "#{@brain2}/brain" ], [ link.to_s ], [ "/opt/lugar/brain", [ "mcp" ], @brain2.to_s ], [ "brain", [ "mcp" ], "#{@brain2}/" ] ].each { |entry| assert mine.(*entry), entry.inspect }
    [ [ "#{@other}/brain" ], [ "brain" ], [ "./brain" ], [ "/lugar/nenhum/brain" ], [ "#{@brain2}/brain", [ "mcp" ], @other.to_s ], [ "#{@brain2}/brain", [ "mcp" ], "" ], [ "#{@brain2}/brain", %w[ mcp x ] ],
      [ "#{@brain2}/brain", nil ], [ "#{@brain2}/brain", [] ], [ "#{@brain2}/brain.py" ], [ "#{@brain2}/outro", [ "mcp" ], @brain2.to_s ], [ nil ], [ 3 ] ].each { |entry| assert_not mine.(*entry), entry.inspect }
  end

  test "changes nothing in the folder" do
    before = picture_of(@brain2)
    sort(services: [ service("com.segundo-cerebro.idle") ], crontab: @machine.line)
    assert_equal before, picture_of(@brain2)
  end

  private
    def service(label, folder: @brain2) = { "name" => "#{label}.plist", "text" => @machine.plist(label, folder:) }
    def process(pid, command) = { "pid" => pid, "command" => command }
    def sort(services: [], crontab: "", processes: []) = Brain2Import::Arrival.running(@brain2.to_s, services:, crontab:, processes:) { |path| Brain2::Computer.new.real(path) }
end
