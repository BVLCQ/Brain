require "test_helper"
require_relative "../../support/switching"

# The name "Brain" in the switch and in the way back (P9-03c, spec/09 §4): the app, its icon, the window's address and the command take it, Brain 2's own leave
# their place whole and come back, and nothing of anybody else is touched. A cut between any two of these moves is SwitchTest's, whose picture has them.
class Brain2::NamesTest < ActiveSupport::TestCase
  include Switching

  setup { import_brain2 }

  test "the app, its icon, the window's address and the command go by the name, and give it back" do
    said = plan_lines
    assert_match(/passa a se chamar “Brain”/, said)
    assert_match(/1 ícone do Brain 2.*“Brain”/m, said)
    assert_match(/“brain” passa a ser deste Brain/, said)
    assert_match(/quem troca é o navegador/, said)
    app = whole(home.join("System/Applications/Brain.app"))

    switch!
    assert_equal [ "Brain", [ "Applications/Brain.app" ], [ "Brain.app" ] ], [ called, icons, links ]
    assert_equal home.join(".local/bin/brain3").binread, home.join(".local/bin/brain").binread
    assert_equal app, whole(Brain2::Aside.place.glob("0001/*.kept").first), "Brain 2's is whole beside the journal"
    assert_empty Brain2::Aside.place.glob("**/*.app"), "under a name that no system takes for an app"
    assert_not standing.incomplete?

    assert_match(/volta a se chamar “Brain 3”.*1 ícone do Brain 2.*volta a ser do Brain 2/m, way_back_lines)
    go_back!
    assert_equal [ "Brain 3", [ "Applications/Brain 3.app", "System/Applications/Brain.app" ], [ "Brain 3.app" ], @before ], [ called, icons, links, @machine.picture ]
    assert_not_predicate Brain2::Aside.current, :keeps?
  end

  test "takes each icon of this Brain 2, whatever it is called and wherever it is, and no other's" do
    @machine.install_icon "Segundo Cérebro"
    @machine.install_icon "Forno", into: home.join("Applications")
    @machine.install_icon "Outra", folder: @workspace.join("outra")
    @machine.install_icon "Padaria", id: nil
    before = @machine.picture

    switch!
    assert_equal %w[ Applications/Brain.app System/Applications/Outra.app System/Applications/Padaria.app ], icons
    go_back!
    assert_equal before, @machine.picture
  end

  test "somebody else's app called Brain keeps its name and its place, and this one goes on as Brain 3 until it is gone" do
    { "of no Brain" => { id: nil }, "of another Brain 2" => { folder: @workspace.join("outra") } }.each do |whose, theirs|
      install_brain2
      FileUtils.rm_rf(home.join("System/Applications/Brain.app"))
      other = @machine.install_icon("brain", into: home.join("Applications"), **theirs)
      assert_no_match(/O nome do app não muda/, plan_lines)
      assert_match(/O app continua a se chamar “Brain 3”: já há neste computador um ícone chamado “Brain”/, plan_lines, whose)

      run = switch!
      assert_equal [ "concluido", "aviso" ], [ run.status, run.steps.find_by(key: "names").state ], whose
      assert_match(/continua a se chamar “Brain 3”/, names_message(run))
      assert_equal [ "Brain 3", [ "Applications/Brain 3.app", "Applications/brain.app" ] ], [ called, icons ], whose
      assert_equal [ false, [ [ :icon_held, nil ] ] ], standing.then { [ it.incomplete?, it.names.left ] }, whose

      FileUtils.rm_rf(other)
      assert_predicate standing, :incomplete?, whose
      switch!
      assert_equal [ "Brain", [ "Applications/Brain.app" ], false ], [ called, icons, standing.incomplete? ], whose
      go_back!
      assert_equal "Brain 3", called
    end
  end

  test "an icon the system does not let go stays, and he never has two of the same name" do
    refuse_moves do
      run = switch!
      assert_match(/O ícone “Brain”, do Brain 2, ficou no lugar.*continua a se chamar “Brain 3”/, names_message(run))
      assert_equal [ "Brain 3", [ "Applications/Brain 3.app", "System/Applications/Brain.app" ], {} ], [ called, icons, Brain2::Aside.current.icons ]
      assert_predicate standing, :incomplete?
    end

    switch!
    assert_equal [ "Brain", [ "Applications/Brain.app" ] ], [ called, icons ]
    go_back!
    assert_equal @before, @machine.picture
  end

  test "takes nothing that he did not read of before his yes" do
    FileUtils.rm_rf(home.join("System/Applications/Brain.app"))
    home.join(".local/bin/brain").delete
    home.join(".local/bin/brain").write("#!/bin/sh\n# de outro programa\n")
    run = start_switch
    @machine.install_icon "Segundo Cérebro"
    home.join(".local/bin/brain").delete

    switch!(run)
    assert_match(/“Segundo Cérebro”, do Brain 2, apareceu depois do seu sim/, names_message(run))
    assert_equal [ [ "Applications/Brain.app", "System/Applications/Segundo Cérebro.app" ], false ], [ icons, home.join(".local/bin/brain").exist? ]
    assert_equal [ true, :make ], standing.then { [ it.incomplete?, it.names.command ] }
  end

  test "keeps the app's name when he read that it stays, and somebody else's icon leaves after his yes" do
    FileUtils.rm_rf(home.join("System/Applications/Brain.app"))
    theirs = @machine.install_icon(id: nil, into: home.join("Applications"))
    run = start_switch
    FileUtils.rm_rf(theirs)

    switch!(run)
    assert_equal [ "Brain 3", true, true ], [ called, standing.names.app, standing.incomplete? ]
    switch!
    assert_equal [ "Brain", false ], [ called, standing.incomplete? ]
  end

  test "a command that is not this Brain 2's is left, in its place or before it on the PATH" do
    command = home.join(".local/bin/brain")
    other = write_bakery(@workspace.join("outra")).join("brain").tap { it.write("#!/bin/sh\n") }
    { "a file" => -> { command.write("#!/bin/sh\necho pao\n") }, "a link to another Brain 2" => -> { command.make_symlink(other) }, "a link to nowhere" => -> { command.make_symlink("/lugar/nenhum") },
      "elsewhere" => -> { @harness_machine.path = other.dirname.to_s } }.each do |what, put|
      install_brain2
      command.delete
      put.call
      before = @machine.names[".local/bin/brain"]
      assert_match(/O comando “brain” é de outro programa/, plan_lines, what)

      run = switch!
      assert_equal [ "concluido", "Brain", before ], [ run.status, called, @machine.names[".local/bin/brain"] ], what
      assert_match(/Este Brain atende por “brain3”/, names_message(run), what)
      assert_not standing.incomplete?, what
      go_back!
      assert_equal [ before ], [ @machine.names[".local/bin/brain"] ], what
    end
  end

  test "a command that nobody had is made, goes on the way back, and is not made again when he takes it away" do
    command = home.join(".local/bin/brain").tap(&:delete)
    assert_match(/“brain” passa a ser deste Brain, e “brain3” continua/, plan_lines)
    switch!
    assert_equal [ "alone", { "services" => 3, "lines" => 1, "icons" => 1 } ], standing.then { [ it.state, it.away ] }
    command.delete
    assert_not_predicate standing, :incomplete?
    switch!
    assert_not_predicate command, :exist?
    go_back!

    switch!
    assert_predicate command, :exist?, "a new switch makes it again"
    assert_match(/“brain” deixa de existir, como antes da troca/, way_back_lines)
    go_back!
    assert_not_predicate command, :exist?
  end

  test "an icon he took away is not made again" do
    FileUtils.rm_rf(home.join("Applications/Brain 3.app"))
    switch!
    assert_equal [ "Brain", [] ], [ called, icons ]
    go_back!
    assert_equal [ "System/Applications/Brain.app" ], icons
  end

  test "what cannot go back stays kept and said, and goes on another day" do
    switch!
    other = @machine.install_icon("Brain", id: nil)
    command = home.join(".local/bin/brain").tap { it.write("#!/bin/sh\n# dele\n") }

    run = go_back!
    assert_equal [ "concluido", "aviso", "Brain 3" ], [ run.status, run.steps.find_by(key: "names").state, called ]
    assert_match(/O comando “brain” do Brain 2 continua guardado aqui.*O ícone “Brain”, do Brain 2, continua guardado aqui/, names_message(run))
    assert_equal "short", events("run_brain2_put_back").last.particulars["outcome"]
    assert_equal [ "returned_short", { "icons" => 1, "command" => 1 } ], standing.then { [ it.state, it.lost ] }
    assert_equal %i[ command_occupied icon_occupied ], standing.names_owed.left.map(&:first).sort
    assert_match(/O que era do Brain 2 neste computador está guardado/, Uninstall.new(items: %w[ service ], delete_data: true).tap(&:valid?).errors.full_messages.join)

    FileUtils.rm_rf(other)
    command.delete
    assert_predicate standing.names_owed, :any?
    assert_equal "rest", go_back!.then { events("run_brain2_put_back").order(:id).last.particulars["outcome"] }
    assert_equal [ @before, "returned" ], [ @machine.picture, standing.state ]
  end

  test "a new switch keeps what an earlier way back still owed" do
    switch!
    other = @machine.install_icon("Outro nome", id: nil)
    FileUtils.mv(other, home.join("System/Applications/Brain.app"))
    go_back!
    FileUtils.rm_rf(home.join("System/Applications/Brain.app"))

    switch!
    assert_equal 1, Brain2::Aside.place.children.size
    go_back!
    assert_equal @before, @machine.picture
  end

  test "goes back with the extension off, where nobody can say whose an icon in the place is" do
    switch!
    turn_off "brain2_import"
    @machine.install_icon
    run = go_back!
    assert_match(/já há outro no lugar dele/, names_message(run))
    assert_equal "Brain 3", called

    FileUtils.rm_rf(home.join("System/Applications/Brain.app"))
    go_back!
    assert_equal @before, @machine.picture
  end

  test "an icon that Brain 2 made again in its place is back already" do
    switch!
    @machine.install_icon
    assert_equal [ true, [ "Brain" ] ], standing.names.then { [ it.any?, it.names ] }
    run = go_back!
    assert_equal [ "feito", @before, false ], [ run.steps.find_by(key: "names").state, @machine.picture, Brain2::Aside.current.keeps? ]
  end

  test "says when a kept icon is nowhere" do
    switch!
    FileUtils.rm_rf(Brain2::Aside.place.glob("0001/*.kept"))
    assert_match(/“Brain”, do Brain 2, não está mais guardado aqui nem no lugar dele/, names_message(go_back!))
    assert_not_predicate Brain2::Aside.current, :keeps?
  end

  test "who switched before the names completes the switch, and an older version's way back gives the name back" do
    switch!
    go_back_by_hand_to_part_b
    assert_equal [ true, "Brain 3" ], [ standing.incomplete?, called ]
    switch!
    assert_equal [ "Brain", false ], [ called, standing.incomplete? ]

    # An older version closes the journal and knows nothing of what is new in it.
    journal { it.merge("returned_at" => Time.current.iso8601) }
    assert_equal [ "Brain 3", "returned_short" ], [ called, standing.state ]
    go_back!
    assert_equal [ "Brain 3", @before[:names] ], [ called, @machine.names ]
  end

  test "an install keeps the name of now, whichever version ran before it" do
    switch!
    Brain::Launcher::Icon.new(@machine.instance, runner: @machine).install
    assert_equal [ "Applications/Brain.app" ], icons

    # The version before the names writes its own again.
    @machine.install_icon("Brain 3", id: Brain::Launcher::Icon::BUNDLE_ID, into: home.join("Applications"))
    assert_predicate standing, :incomplete?
    Brain::Launcher::Icon.new(@machine.instance, runner: @machine).install
    assert_equal [ [ "Applications/Brain.app" ], false ], [ icons, standing.incomplete? ]

    go_back!
    Brain::Launcher::Icon.new(@machine.instance, runner: @machine).install
    assert_equal @before, @machine.picture
  end

  test "a computer whose command is another Brain's keeps every name" do
    command = home.join(".local/bin/brain3")
    command.write(command.read.sub(/^BRAIN_DATA_DIR=.*/, "BRAIN_DATA_DIR='/outra/pasta'"))
    before = @machine.names
    assert_match(/O ícone e o comando deste computador são de outro Brain/, plan_lines)
    switch!
    assert_equal [ "Brain 3", before, false ], [ called, @machine.names, standing.incomplete? ]
  end

  test "on Linux the menu's entry is the same file with the other name, and Brain 2's two entries leave and come back" do
    linux("linux") do |menu, desktop|
      before = [ menu, desktop ].map { whole(it) }
      run = Brain2::Switch.start(Brain2::Switch.plan).tap(&:execute_now).reload
      assert_equal "feito", run.steps.find_by(key: "names").state, names_message(run)
      assert_equal [ [ "brain3.desktop" ], [] ], [ menu, desktop ].map { |place| place.children.map { it.basename.to_s } }
      assert_match(/^Name=Brain\nComment=Abre o Brain$/, menu.join("brain3.desktop").read)

      Brain2::Switch.start_back(Brain2::Switch.way_back).execute_now
      assert_equal before, [ menu, desktop ].map { whole(it) }
    end
  end

  test "on Windows the shortcut that the service cannot reach takes the name at the next click" do
    linux("wsl2") do |menu, _|
      menu.join("brain3.desktop").delete
      @machine.refuse << /powershell/
      run = Brain2::Switch.start(Brain2::Switch.plan).tap(&:execute_now).reload
      assert_match(/No Windows, ele muda no próximo clique/, names_message(run))
      assert_equal [ "concluido", "Brain", false ], [ run.status, called, Brain2::Switch::Standing.new.incomplete? ]
    end
  end

  private
    def home = Pathname(@harness_machine.root)
    def called = Brain::AppName.at(Health::Checks.machine.data_dir)
    def icons = %w[ Applications System/Applications ].flat_map { home.join(it).glob("*.app") }.map { it.relative_path_from(home).to_s.unicode_normalize }.sort
    def links = Health::Checks.machine.data_dir.join("start-link").glob("*.app").map { it.basename.to_s }
    def plan_lines = on_a_mac { acting_as(:owner) { Brain2::Switch.plan } }.lines.map(&:to_s).join("\n")
    def way_back_lines = on_a_mac { acting_as(:owner) { Brain2::Switch.way_back } }.lines.map(&:to_s).join("\n")
    def names_message(run) = run.steps.find_by(key: "names").message.to_s
    def events(action) = Event.where(action:)

    # The system keeps the apps of its folder from this program, as macOS may.
    def refuse_moves
      apps = home.join("System/Applications")
      apps.chmod(0o555)
      yield
    ensure
      apps.chmod(0o755)
    end

    def journal
      path = Brain2::Aside.place.join("0001/journal.json")
      path.write(JSON.generate(yield(JSON.parse(path.read))))
    end

    # The computer and the journal as the switch left them before it had the names.
    def go_back_by_hand_to_part_b
      on_a_mac { Brain2::Names.new(@brain2.to_s).give_back(Brain2::Aside.current) }
      journal { it.except("icons", "command", "names_at") }
      assert_equal @before[:names], @machine.names
    end

    def linux(kind)
      menu, desktop = home.join(".local/share/applications"), home.join("Desktop")
      [ menu, desktop ].each(&:mkpath)
      entry = "[Desktop Entry]\nName=Brain\nX-segundo-cerebro-launcher=true\nX-SegundoCerebroHome=#{@brain2}\n"
      [ menu, desktop ].each { it.join("brain.desktop").write(entry) }
      Brain::Launcher::Icon.new(@machine.instance("linux"), runner: @machine).install
      Brain::Platform.as(kind) { acting_as(:owner) { yield menu, desktop } }
    end

    # Every file under it, by its place, with its bytes and its mode.
    def whole(place) = place.glob("**/*").select(&:file?).to_h { [ it.relative_path_from(place).to_s, [ it.binread, it.stat.mode ] ] }
end
