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

  test "waits for a round of Brain 2, and says what it cannot tell, with nothing changed" do
    { round_at_work: -> { @machine.open_bridge(pid: 7, command: "python3 #{@brain2}/brain nightly") },
      screen_unsure: -> { @machine.open_bridge(pid: 7, command: "python3 ./brain serve") },
      service_unread: -> { @machine.install("com.segundo-cerebro.decider", "<plist>", load: false) },
      crontab_unread: -> { @machine.refuse << /\Acrontab -l/; @machine.code = 2 },
      processes_unread: -> { @machine.refuse << /\Aps / } }.each do |reason, break_it|
      install_brain2
      run = start_switch
      break_it.call
      before = @machine.picture

      assert_equal I18n.t(reason, scope: "brain2_switch.failures", name: "com.segundo-cerebro.decider.plist"), assert_raises(Brain::Error::Validation) { plan }.message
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
    @machine.crontab += "#{@machine.line(other)}\n"

    said = plan.lines.map(&:to_s).join("\n")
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
    seen = plan
    queue(Backup::KIND) { assert_busy(:copying) { Brain2::Switch.start(seen) } }
    queue(AutoSync::KIND) { assert_busy(:syncing) { Brain2::Switch.start(seen) } }
    queue(Brain2::Import::KIND) { assert_busy(:running) { Brain2::Switch.start(seen) } }
    queue(Brain2::Switch::BACK) do
      assert_busy(:switching) { Brain2::Switch.start(seen) }
      assert_equal I18n.t("auto_sync.refusals.switching"), AutoSync.busy
      assert_equal I18n.t("imports.refusals.switching"), Brain2::Import.busy
      assert_nil AutoSync::Schedule.tick
      available, Backup::Restore.availability = Backup::Restore.availability, -> { true }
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
