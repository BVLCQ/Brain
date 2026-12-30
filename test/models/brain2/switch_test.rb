require "test_helper"
require_relative "../../support/switching"

# The switch from Brain 2 and the way back (P9-03a, spec/09 §4, ADR-0036): the drill, a cut between any two moves of either job, who
# may, and what is said and not touched.
class Brain2::SwitchTest < ActiveSupport::TestCase
  include Switching

  DONE = %w[ feito feito feito ].freeze

  setup { import_brain2 }

  test "the drill: one Brain works at a time, there and back, and Brain 2 comes back byte for byte" do
    folder_before = picture_of(@brain2)
    assert_nil standing.state

    run = switch!
    assert_equal [ "concluido", DONE ], [ run.status, run.steps.map(&:state) ], run.steps.filter_map(&:message).to_s
    assert_equal [ {}, Set[], "MAILTO=\"\"\n0 7 * * * /bin/date\n", {} ], [ *@machine.picture.values, @machine.processes ]
    assert_equal [ "alone", { "services" => 3, "lines" => 1 }, {} ], standing.then { [ it.state, it.away, it.on ] }
    assert_equal 1, folder.path.children.count { it.basename.to_s.start_with?("brain-backup-") }, "the copy he was promised"
    assert_equal [ { "lines" => 1, "services" => 3 } ], events("run_brain2_set_aside").map(&:particulars)

    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    back = go_back!
    assert_equal [ "concluido", DONE ], [ back.status, back.steps.map(&:state) ], back.steps.filter_map(&:message).to_s
    assert_equal @before, @machine.picture, "his services, their modes, which were on, and the crontab"
    assert_not AutoSync::Settings.current.enabled?
    assert_equal "returned", standing.state
    assert_equal 1, events("run_brain2_put_back").size
    assert_equal folder_before, picture_of(@brain2), "nothing in his Brain 2's folder was written, nor its times"
    assert_equal 3, Brain2::Aside.place.glob("0001/*.plist").size, "what was kept is not deleted"

    assert_equal "concluido", switch!.status, "and he may switch again"
    assert_equal [ 2, "alone" ], [ Brain2::Aside.place.children.size, standing.state ]
  end

  test "a cut before any move of the switch can go on, and can go back" do
    each_cut(-> { start_switch }) do |run, where|
      assert_not_equal "alone", standing.state, where unless @machine.picture.values.first.empty?
      on_a_mac { acting_as(:owner) { assert run.resume } }
      assert_equal "concluido", switch!(run).status, where
      assert_equal [ "alone", 1 ], [ standing.state, events("run_brain2_set_aside", run).size ], where
      assert_equal "concluido", go_back!.status, where
      assert_equal @before, @machine.picture, where
    end

    each_cut(-> { start_switch }) do |run, where|
      next if Brain2::Aside.current.nil?

      assert_equal "concluido", go_back!.status, where
      assert_equal [ "cancelado", @before ], [ run.reload.status, @machine.picture ], where
    end
  end

  test "a cut before any move of the way back can go on, and can switch again" do
    before = -> { switch!; start_back }
    each_cut(before) do |run, where|
      on_a_mac { acting_as(:owner) { assert run.resume } }
      assert_equal "concluido", go_back!(run).status, where
      assert_equal @before.except(:crontab), @machine.picture.except(:crontab), where
      assert_equal @before[:crontab], @machine.crontab, where
    end

    each_cut(before) do |run, where|
      assert_equal "concluido", switch!.status, where
      assert_equal [ "cancelado", "alone" ], [ run.reload.status, standing.state ], where
      go_back!
      assert_equal @before, @machine.picture, where
    end
  end

  test "goes back with the extension off, and on an older database that knows nothing of the switch" do
    switch!
    turn_off "brain2_import"
    Run.where(kind: Brain2::Switch::KINDS).each { |run| run.steps.each(&:delete); run.delete }

    assert_equal "unseen", standing.state
    assert_equal "concluido", go_back!.status
    assert_equal @before, @machine.picture
  end

  test "goes back after a restart of the computer, which turned nothing of Brain 2 on" do
    switch!
    @machine.loaded.clear
    assert_equal "alone", standing.state
    go_back!
    assert_equal @before, @machine.picture
  end

  test "asks this computer for nothing until he asks for the switch, and then only by the tools it knows" do
    assert_empty @machine.calls
    Brain2::Switch::Standing.new.state
    assert_empty @machine.calls

    switch!
    go_back!
    assert_equal %w[ crontab kill launchctl ps ], @machine.calls.map(&:first).uniq.sort
    assert_equal [ %w[ kill -TERM 4242 ] ], @machine.calls.select { it.first == "kill" }, "asked to end, never forced"
  end

  test "what Brain 2 wrote since the import is told before his yes, and after it" do
    assert_not plan.wrote?
    write_in_brain2
    assert_predicate plan, :wrote?
    assert_includes plan.lines.first.to_s, "gravou algo depois da importação"

    run = start_switch
    write_in_brain2 "outra"
    switch!(run)
    step = run.steps.find_by(key: "stop")
    assert_equal [ "concluido", "aviso" ], [ run.status, step.state ]
    assert_match(/gravou algo depois do seu sim/, step.message)
    assert_equal "alone", standing.state
  end

  test "a routine the system does not turn on now is back in its place, and said by name" do
    { refuse: "says no", deaf: "says done, and did nothing" }.each do |how, what|
      switch!
      @machine.public_send(how) << /bootstrap .*idle/
      run = go_back!
      step = run.steps.find_by(key: "put_back")

      assert_equal [ "concluido", "aviso" ], [ run.status, step.state ], what
      assert_match(/com\.segundo-cerebro\.idle/, step.message)
      assert_no_match(/nightly|watchdog/, step.message)
      assert_equal @before[:files], @machine.picture[:files]
      assert_equal @before[:loaded] - [ "com.segundo-cerebro.idle" ], @machine.loaded
      install_brain2
    end
  end

  test "signals only the program that is Brain 2's at that moment, by its number and its command" do
    vim = "/usr/bin/vim /home/voce/receitas.txt"
    after = ->(argv) { @machine.calls.index { argv === it }&.then { |at| @machine.calls.drop(at + 1) } }
    # The number goes to another program while the routines are let go; or between the look at the screens and the signal.
    { "while the routines go" => -> { after.(->(argv) { argv[1] == "bootout" }) }, "after the look" => -> { after.(%w[ crontab - ])&.then { it if it.count { |argv| argv.first == "ps" } > 1 } } }.each do |moment, came|
      install_brain2
      @machine.before = -> { @machine.processes[4242] = vim if came.call }
      run = switch!
      assert_equal [ [], { 4242 => vim }, "concluido" ], [ @machine.calls.select { it.first == "kill" }, @machine.processes, run.status ], moment
    end
  end

  test "a number used again as the screen closes is not the screen" do
    @machine.heir = "/usr/bin/vim /home/voce/receitas.txt"
    assert_equal "concluido", switch!.status
    assert_equal({ 4242 => @machine.heir }, @machine.processes)
  end

  test "a screen and a round started through a link are Brain 2's" do
    link = @workspace.join("bin").tap(&:mkpath).join("brain").tap { File.symlink(@brain2.join("brain"), it) }
    @machine.open_bridge(command: "/opt/homebrew/bin/python3 #{link} serve --port 8787")
    assert_includes plan.lines.map(&:to_s), I18n.t("brain2_switch.plan.screen")
    assert_equal "concluido", switch!.status
    assert_empty @machine.processes

    install_brain2
    @machine.open_bridge(pid: 7, command: "python3 #{link} nightly")
    assert_equal I18n.t("brain2_switch.failures.round_at_work"), assert_raises(Brain::Error::Validation) { plan }.message
  end

  test "reads the accents of a command as ps prints them with no language" do
    folder = write_bakery(@workspace.join("maçã pão à")).tap { it.join("brain").write("#!\n") }
    printed = "#{folder}/brain".gsub(/[^\x00-\x7F]/) { |letter| letter.bytes.map { it == 0xA0 ? "\\240" : it < 0xA0 ? "M^#{(it - 0x80 + 64).chr}" : "M-#{(it & 0x7F).chr}" }.join }
    assert_includes printed, "M-CM-'"
    @machine.processes.replace(7 => "#{printed} serve", 8 => "/bin/echo M-C")
    assert_equal [ "#{folder}/brain serve", "/bin/echo M-C" ], Brain2::Computer.new.processes.map { it["command"] }
    assert_equal [ 7 ], on_a_mac { Brain2::Switch.running(folder.to_s) }["screens"]
  end

  test "the way back turns this Brain's Auto-sync off again when he turned it on since it stopped" do
    { "failed" => :retry, "cut" => :resume }.each do |how, take_up|
      install_brain2
      switch!
      run = start_back
      kept = Brain2::Aside.place.glob("0001/*idle.plist").first
      bytes = kept.binread
      if how == "failed"
        kept.write("torto")
        go_back!(run)
        kept.binwrite(bytes)
      else
        @machine.before = -> { raise Switching::Cut }
        assert_raises(Switching::Cut) { go_back!(run) }
        @machine.before = nil
      end
      assert_equal "pulado", run.reload.steps.find_by(key: "quiet").state, how
      acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
      acting_as(:owner) { on_a_mac { assert run.public_send(take_up) } }

      queue(AutoSync::KIND) do
        go_back!(run)
        assert_empty @machine.loaded, "#{how}: nothing goes back beside a round of this Brain"
        assert_equal [ "falhou", I18n.t("brain2_switch.failures.round_here") ], [ run.status, run.steps.find(&:failed?)&.message ], how
      end
      acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
      acting_as(:owner) { on_a_mac { run.retry } }
      assert_equal "concluido", go_back!(run).status, how
      assert_equal [ false, @before ], [ AutoSync::Settings.current.enabled?, @machine.picture ], how
      assert_match(/O Auto-sync deste Brain tinha sido ligado de novo/, run.steps.find_by(key: "put_back").message, how)
    end
  end

  test "a switch taken up after Brain 2 came back on does not say that only this one is on" do
    run = start_switch
    just_before(Brain2::Switch, :numbers) { raise Switching::Cut }
    assert_raises(Switching::Cut) { switch!(run) }
    @machine.install "com.segundo-cerebro.idle"
    acting_as(:owner) { on_a_mac { assert run.reload.resume } }

    assert_equal "concluido", switch!(run).status
    assert_equal [ "again", { "services" => 1 } ], standing.then { [ it.state, it.on ] }
  end

  test "a crontab that comes empty on the way back is not written over" do
    switch!
    left, run = @machine.crontab, start_back
    @machine.refuse << /\Acrontab -l/
    @machine.code = 1
    go_back!(run)
    assert_equal [ "falhou", I18n.t("brain2_switch.failures.crontab_empty") ], [ run.status, run.steps.find(&:failed?).message ]
    assert_equal left, @machine.crontab

    @machine.refuse.clear
    acting_as(:owner) { on_a_mac { run.retry } }
    assert_equal "concluido", go_back!(run).status
    assert_equal @before, @machine.picture
  end

  test "a crontab that had only Brain 2's line gets it back" do
    install_brain2(crontab: "#{@machine.line}\n")
    switch!
    assert_equal "", @machine.crontab
    assert_equal "concluido", go_back!.status
    assert_equal @before, @machine.picture
  end

  test "writes nothing over a crontab that is not the one it read" do
    computer = Brain2::Computer.new
    refused = assert_raises(Brain2::Computer::Refused) { computer.write_crontab("outra\n", was: "a de antes\n") }
    assert_equal [ :crontab_changed, @before[:crontab] ], [ refused.reason, @machine.crontab ]
  end

  test "a file that changed while the system let it go is not deleted, and comes back on" do
    run, file, novo = start_switch, @machine.agents.join("com.segundo-cerebro.idle.plist"), @machine.plist("com.segundo-cerebro.idle") + "<!-- novo -->"
    changed = false
    @machine.before = -> { changed ||= file.write(novo) if @machine.calls.last[1] == "bootout" }
    switch!(run)
    assert_equal [ "falhou", novo ], [ run.status, file.read ]

    @machine.before = nil
    acting_as(:owner) { on_a_mac { run.retry } }
    assert_equal "concluido", switch!(run).status
    go_back!
    assert_equal [ novo, @before[:loaded] ], [ file.read, @machine.loaded ]
  end

  test "a service is known to the system by the label inside its file" do
    @machine.install "com.segundo-cerebro.nightly", @machine.plist("com.segundo-cerebro.nightly.antiga")
    @before = @machine.picture
    assert_equal "concluido", switch!.status
    assert_empty @machine.loaded
    go_back!
    assert_equal @before, @machine.picture
  end

  test "the copy, then the journal, are on the disk before the system lets a service go" do
    log = []
    was, Brain2::Aside.disk = Brain2::Aside.disk, DurableSpy.new(log)
    @machine.before = -> { log << [ :run, @machine.calls.last[1] ] }
    switch!
    first = log.first(log.index([ :run, "bootout" ])).select { it.first == :file }.map { File.basename(it.last) }
    assert_equal %w[ 1-com.segundo-cerebro.idle.plist journal.json ], first.last(2)
  ensure
    Brain2::Aside.disk = was
  end

  test "does not mix the routines of two Brain 2s" do
    switch!
    journal = Brain2::Aside.place.join("0001/journal.json")
    journal.write(JSON.generate(JSON.parse(journal.read).merge("folder" => write_bakery(@workspace.join("outra")).to_s)))
    @machine.install "com.segundo-cerebro.idle"
    before = @machine.picture
    run = switch!
    assert_equal [ "falhou", I18n.t("brain2_switch.failures.other_kept") ], [ run.status, run.steps.find(&:failed?).message ]
    assert_equal before, @machine.picture
  end

  test "each job is in the History once, however many times its last step runs" do
    { switch! => :record_brain2_set_aside, go_back! => :record_brain2_put_back }.each do |run, record|
      assert_no_difference(-> { Event.count }) { acting_as(:owner) { run.public_send(record, **Brain2::Switch.numbers) } }
    end
  end

  test "nobody can tell while a screen does not say whose it is" do
    switch!
    @machine.open_bridge(pid: 7, command: "python3 ./brain serve")
    assert_equal [ "unseen", nil ], standing.then { [ it.state, it.on ] }
  end

  test "after the way back, says what of Brain 2 is not in place or not on" do
    switch!
    go_back!
    assert_equal [ "returned", {} ], standing.then { [ it.state, it.lost ] }
    @machine.loaded.delete("com.segundo-cerebro.idle")
    assert_equal [ "returned_short", { "services" => 1 } ], standing.then { [ it.state, it.lost ] }
    @machine.agents.children.each(&:delete)
    @machine.crontab = ""
    assert_equal [ "returned_short", { "services" => 3, "lines" => 1 } ], standing.then { [ it.state, it.lost ] }
    @machine.refuse << /\Acrontab -l/
    @machine.code = 2
    assert_equal "unseen", standing.state
  end

  test "a computer with no crontab program has no line of Brain 2's, and one whose program does not answer is not read" do
    @machine.refuse << /\Acrontab -l/
    @machine.code = :none
    on_a_mac do
      assert_equal :crontab_unread, assert_raises(Brain2::Computer::Refused) { Brain2::Computer.new.crontab }.reason
      Brain2::Computer.program = ->(name) { name != "crontab" }
      assert_equal "", Brain2::Computer.new.crontab
    end
  end

  test "a checkout, or a Brain that is not installed, asks this computer for nothing, with something kept too" do
    switch!
    @machine.calls.clear
    @health_machine.installed = false
    assert_equal [ "unseen", {}, nil ], standing.then { [ it.state, it.away, it.on ] }
    assert_equal I18n.t("brain2_switch.refusals.not_installed"), assert_raises(Brain::Error::Validation) { start_back }.message
    assert_empty @machine.calls
  end

  test "Desinstalar waits for either job" do
    messages = -> { Uninstall.new(items: %w[ service ]).tap(&:valid?).errors.full_messages }
    [ -> { start_switch }, -> { start_back } ].each do |start|
      run = start.call
      assert_includes messages.call, I18n.t("uninstalls.errors.switching")
      switch!(run)
      assert_not_includes messages.call, I18n.t("uninstalls.errors.switching")
    end
  end

  test "waits for a round of Brain 2, and says what it cannot tell, with nothing changed" do
    { round_at_work: -> { @machine.open_bridge(pid: 7, command: "python3 #{@brain2}/brain nightly") },
      screen_unsure: -> { @machine.open_bridge(pid: 7, command: "python3 ./brain serve") },
      service_unread: -> { @machine.install("com.segundo-cerebro.decider", "<plist>", load: false) },
      crontab_unread: -> { @machine.refuse << /\Acrontab -l/; @machine.code = 2 },
      line_unread: -> { @machine.crontab = "0 9 * * * cd ~/padaria && ./brain nightly # segundo-cerebro nightly\n" },
      processes_unread: -> { @machine.refuse << /\Aps / } }.each do |reason, break_it|
      install_brain2
      run = start_switch
      break_it.call
      before = @machine.picture

      name = reason == :line_unread ? @machine.crontab.chomp : "com.segundo-cerebro.decider.plist"
      assert_equal I18n.t(reason, scope: "brain2_switch.failures", name:), assert_raises(Brain::Error::Validation) { plan }.message
      assert_equal "falhou", switch!(run).status, reason
      assert_equal before, @machine.picture, reason
      assert_nil Brain2::Aside.current, reason
      acting_as(:owner) { run.cancel }
    end
  end

  test "a system that does not let go stops the job in words, and it goes on later" do
    { /bootout/ => :service_stays, /\Acrontab -\z/ => :crontab_stays }.each do |command, reason|
      install_brain2
      @machine.refuse << command
      run = switch!
      assert_equal "falhou", run.status
      assert_equal I18n.t(reason, scope: "brain2_switch.failures", name: "com.segundo-cerebro.idle.plist"), run.steps.find(&:failed?).message
      assert_equal "halfway", standing.state

      @machine.refuse.clear
      acting_as(:owner) { on_a_mac { run.retry } }
      assert_equal "concluido", switch!(run).status
      go_back!
      assert_equal @before, @machine.picture
    end
  end

  test "a system that does not say whether a routine is on is not taken for one that says no" do
    @machine.refuse << /launchctl print/
    @machine.code = :none
    run = switch!
    assert_equal [ "falhou", I18n.t("brain2_switch.failures.service_unknown", name: "com.segundo-cerebro.idle.plist") ], [ run.status, run.steps.find(&:failed?).message ]
    assert_equal @before, @machine.picture
  end

  test "a copy cut in its middle is made again" do
    run = start_switch
    just_before(File, :rename) { raise Switching::Cut }
    assert_raises(Switching::Cut) { switch!(run) }
    assert_equal [ @before, nil ], [ @machine.picture, Brain2::Aside.current ]
    acting_as(:owner) { on_a_mac { run.reload.resume } }

    assert_equal "concluido", switch!(run).status
    assert_equal %w[ cancelado concluido ], Run.where(kind: Backup::KIND).order(:id).map(&:status)
  end

  test "asks the screen to close and never forces it" do
    @machine.stubborn = true
    run = switch!
    assert_equal [ "falhou", I18n.t("brain2_switch.failures.screen_stays") ], [ run.status, run.steps.find(&:failed?).message ]
    assert_includes @machine.processes, 4242
  end

  test "stops before anything of Brain 2 when the copy does not end" do
    run = start_switch
    FileUtils.rm_rf(folder.path)
    switch!(run)

    assert_equal [ "falhou", "copy" ], [ run.status, run.steps.find(&:failed?).key ]
    assert_equal [ @before, nil ], [ @machine.picture, Brain2::Aside.current ]
  end

  test "leaves another Brain 2's and his own in place, and names his" do
    other = @workspace.join("outra").tap(&:mkpath)
    @machine.install "com.segundo-cerebro.nightly.outra-11111111", @machine.plist("x", folder: other)
    @machine.install "com.voce-demo.forno", @machine.plist("x")
    @machine.crontab += "#{@machine.line(other)}\n0 7 * * * cd #{@brain2} && ./brain digest\n"

    said = plan.lines.map(&:to_s).join("\n")
    assert_match(/1 linha da agenda deste computador que cita a pasta.*cd .*padaria && \.\/brain digest/m, said)
    assert_match(/1 rotina que cita a pasta.*com\.voce-demo\.forno\.plist.*2 rotinas de outro Brain 2/m, said)
    switch!
    assert_equal %w[ com.segundo-cerebro.nightly.outra-11111111.plist com.voce-demo.forno.plist ], @machine.picture[:files].keys.sort
    assert_includes @machine.crontab, other.to_s
  end

  test "never writes over a file that took the place of one it kept, and says so" do
    switch!
    @machine.install "com.segundo-cerebro.idle", "de outra pessoa", load: false
    back = go_back!

    assert_equal "de outra pessoa", @machine.agents.join("com.segundo-cerebro.idle.plist").read
    assert_match(/Já havia outro arquivo no lugar de 1 rotina.*com\.segundo-cerebro\.idle\.plist/, back.steps.find_by(key: "put_back").message)
    assert_not_includes @machine.loaded, "com.segundo-cerebro.idle", "nor turns it on"
  end

  test "keeps what he changed in his crontab meanwhile, and gives back only its lines" do
    switch!
    @machine.crontab += "5 5 * * * /bin/pao"
    go_back!
    assert_equal "MAILTO=\"\"\n0 7 * * * /bin/date\n5 5 * * * /bin/pao\n#{@machine.line}\n", @machine.crontab
  end

  test "says when Brain 2 is on again, and stops it once more" do
    switch!
    @machine.install "com.segundo-cerebro.idle", @machine.plist("novo")
    @machine.open_bridge
    assert_equal [ "again", { "services" => 1, "screens" => 1 } ], standing.then { [ it.state, it.on ] }

    switch!
    assert_equal [ "alone", 1 ], [ standing.state, Brain2::Aside.place.children.size ]
    go_back!
    assert_equal @machine.plist("novo"), @machine.agents.join("com.segundo-cerebro.idle.plist").read, "as it last was"
    assert_equal @before[:files].keys, @machine.picture[:files].keys
  end

  test "a copy that is not as it was kept is never put in place" do
    switch!
    Brain2::Aside.place.glob("0001/*.plist").first.write("torto")
    back = go_back!
    assert_equal [ "falhou", I18n.t("brain2_switch.failures.copy_broken") ], [ back.status, back.steps.find(&:failed?).message ]
  end

  test "does nothing while the journal does not read, and says where the files are" do
    switch!
    Brain2::Aside.place.join("0001/journal.json").write("{")
    assert_equal "unread", standing.state
    [ -> { start_switch }, -> { start_back } ].each { |press| assert_match(/brain2-switch/, assert_raises(Brain::Error::Validation, &press).message) }
  end

  test "is his in person alone, at the computer" do
    seen = plan
    %i[ agent relay unattended system ].each do |who|
      assert_no_difference -> { Run.count }, who do
        assert_raises(Brain::Error, who.to_s) { acting_as(who) { Brain2::Switch.start(seen) } }
      end
    end
    assert_raises(Brain::Error::ForbiddenPresence) { Current.set(presence: "owner", via: "phone") { Brain2::Switch.start(seen) } }

    run = start_switch
    just = Run.find(run.id)
    just.update!(status: Run::STATUSES[:failed])
    just.steps.first.fail_with("x")
    %i[ agent relay unattended ].each { |who| assert_raises(Brain::Error, who.to_s) { acting_as(who) { just.retry } } }
    assert_equal @before, @machine.picture

    acting_as(:owner) { on_a_mac { run.reload.retry } }
    switch!(run)
    way_back = on_a_mac { acting_as(:owner) { Brain2::Switch.way_back } }
    %i[ agent relay unattended system ].each { |who| assert_raises(Brain::Error, who.to_s) { acting_as(who) { Brain2::Switch.start_back(way_back) } } }
    assert_raises(Brain::Error::ForbiddenPresence) { Current.set(presence: "owner", via: "phone") { Brain2::Switch.start_back(way_back) } }
    back = start_back
    back.update!(status: Run::STATUSES[:failed])
    back.steps.first.fail_with("x")
    %i[ agent relay unattended ].each { |who| assert_raises(Brain::Error, who.to_s) { acting_as(who) { back.retry } } }
    assert_empty @machine.loaded
  end

  test "is not offered before a report that matches, nor in a Brain that is not installed" do
    @health_machine.installed = false
    assert_equal :not_installed, Brain2::Switch.held
    @health_machine.installed = true
    assert_nil Brain2::Switch.held

    imported = Run.find_by!(kind: Brain2::Import::KIND)
    imported.record_import(imported.arguments["report"].deep_merge("brain2" => { "altered" => true }))
    assert_equal :report_off, Brain2::Switch.held
    assert_raises(Brain::Error::Validation) { plan }
    imported.update!(arguments: imported.arguments.except("report"))
    assert_equal :no_report, Brain2::Switch.held
  end

  test "never works beside an import, a copy, a round of Auto-sync or another switch, both ways round" do
    seen, available = plan, Backup::Restore.availability
    queue(Backup::KIND) { assert_busy(:copying) { Brain2::Switch.start(seen) } }
    queue(AutoSync::KIND) { assert_busy(:syncing) { Brain2::Switch.start(seen) } }
    queue(Brain2::Import::KIND) { assert_busy(:running) { Brain2::Switch.start(seen) } }
    queue(Brain2::Switch::BACK) do
      assert_busy(:switching) { Brain2::Switch.start(seen) }
      assert_equal I18n.t("auto_sync.refusals.switching"), AutoSync.busy
      assert_equal I18n.t("imports.refusals.switching"), Brain2::Import.busy
      assert_equal I18n.t("backups.refusals.switching"), Backup.busy
      assert_equal I18n.t("exports.refusals.drive_switching"), Export::Drive.busy
      assert_equal I18n.t("doors.calendar.sending.switching"), Doors::Calendar::Sending.busy
      assert_equal I18n.t("doors.folder.sending.switching"), Doors::Folder::Sending.busy
      assert_no_difference(-> { Run.count }) { Backup::Schedule.tick(schedule: Struct.new(:settings) { def due?(_) = true }.new(Backup::Settings.current)) }
      assert_no_difference(-> { Run.count }, "with a round due") { due_round }
      Backup::Restore.availability = -> { true }
      refused = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Current.set(via: "ui") { Backup::Restore.send(:start, nil, by: Backup::InPerson.now) } } }
      assert_match(/A troca com o Brain 2 está em andamento/, refused.message)
    ensure
      Backup::Restore.availability = available
    end
  end

  test "a round that began before the way back is waited for, with no other to come" do
    switch!
    acting_as(:owner) { Preference.current.change_auto_sync(enabled: true) }
    run = start_back
    queue(AutoSync::KIND) do
      go_back!(run)
      assert_equal [ "falhou", I18n.t("brain2_switch.failures.round_here") ], [ run.status, run.steps.find(&:failed?).message ]
      assert_not AutoSync::Settings.current.enabled?
      assert_empty @machine.loaded
    end
    acting_as(:owner) { run.retry }
    assert_equal "concluido", go_back!(run).status
  end

  test "his Brain 2's folder gone, neither job touches anything" do
    run, away = start_switch, @workspace.join("longe")
    FileUtils.mv(@brain2, away)
    assert_equal "falhou", switch!(run).status
    assert_match(/não está onde estava/, run.steps.find_by(key: "stop").message)
    assert_equal @before, @machine.picture
    FileUtils.mv(away, @brain2)

    switch!
    FileUtils.mv(@brain2, away)
    assert_match(/não está onde estava/, assert_raises(Brain::Error::Validation) { start_back }.message)
    assert_empty @machine.loaded
  end

  test "Desinstalar does not delete the data folder while Brain 2's routines are in it" do
    switch!
    uninstall = -> { Uninstall.new(items: %w[ service ], delete_data: true).tap(&:valid?).errors.full_messages.join }
    assert_match(/rotinas do Brain 2 estão guardadas/, uninstall.call)
    go_back!
    assert_no_match(/rotinas do Brain 2 estão guardadas/, uninstall.call)
  end

  test "on Linux only the crontab and the screen are its own, and a unit that names the folder is told" do
    units = Pathname(@harness_machine.root).join(".config/systemd/user").tap(&:mkpath)
    units.join("forno.service").write("ExecStart=#{@brain2}/brain decide\n")
    Brain::Platform.as("wsl2") do
      acting_as(:owner) do
        seen = Brain2::Switch.plan
        assert_match(/forno\.service/, seen.lines.map(&:to_s).join)
        run = Brain2::Switch.start(seen).tap(&:execute_now).reload
        assert_equal "concluido", run.status, run.steps.filter_map(&:message).to_s
        assert_equal [ "MAILTO=\"\"\n0 7 * * * /bin/date\n", {}, true ], [ @machine.crontab, @machine.processes, units.join("forno.service").exist? ]
        Brain2::Switch.start_back(Brain2::Switch.way_back).execute_now
      end
    end
    assert_equal @before, @machine.picture
    assert_empty @machine.calls.select { it.first == "launchctl" }
  end

  private
    # The schedule's look at the very time of a round.
    def due_round
      acting_as(:owner) { Preference.current.arrange_auto_sync(AutoSync::Settings.current.with(enabled: true, times: [ "05:00" ])) }
      acting_as(:system) { AutoSync::Schedule.tick(now: Current.zone.parse("#{Current.today} 05:01")) }
    end

    def plan = on_a_mac { acting_as(:owner) { Brain2::Switch.plan } }
    def events(action, run = nil) = Event.where({ action:, eventable_id: run&.id }.compact)

    def write_in_brain2(name = "nova")
      @brain2.join("vault/RAW/2026/11/meetings/#{name}.md").write("# #{name}\n")
    end

    def assert_busy(reason, &)
      assert_equal I18n.t(reason, scope: "imports.refusals"), assert_raises(Brain::Error::Validation) { acting_as(:owner, &) }.message
    end

    # A run of the kind waiting in the queue, as far as anybody can tell.
    def queue(kind)
      run = Run.create!(kind:, status: Run::STATUSES[:queued], presence: "owner", actor_kind: "owner", arguments: {})
      yield
    ensure
      run&.delete
    end

    # The job cut right before each command of the system and each file that goes in or out, one cut each time, on a computer made anew.
    def each_cut(start)
      moves = nil
      (0..).each do |at|
        install_brain2
        run = start.call.tap { skip_the_copy(it) }
        count = -1
        cut = -> { raise Switching::Cut if (count += 1) == at }
        @machine.before = cut
        %i[ rename delete ].each { arm it, cut }
        begin
          switch!(run)
          moves = at
        rescue Switching::Cut
          nil
        end
        Seam::HOOKS.clear
        @machine.before = nil
        # What is left once the run is over is its lock's file.
        break moves ||= at if run.reload.succeeded?

        assert_predicate run, :interrupted?
        yield run, "cut #{at}"
      end
      assert_operator moves, :>=, 10, "there were moves to cut"
    end

    # The seam answers one call; this one arms itself again.
    def arm(move, cut) = just_before(File, move) { arm(move, cut); cut.call }

    def skip_the_copy(run)
      made = Run.create!(kind: Backup::KIND, status: Run::STATUSES[:succeeded], presence: "owner", actor_kind: "owner", arguments: {})
      run.update!(arguments: run.arguments.merge("backup" => made.id))
    end
end
