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

  test "with no icon of this Brain's, Brain 2's never leaves him with none: one is made, said before his yes, and goes on the way back" do
    ours.each { FileUtils.rm_rf(it) }
    before = @machine.names
    assert_match(/Este Brain está sem ícone neste computador\. .* a troca faz um para este Brain, chamado “Brain”\. Voltar para o Brain 2 tira esse ícone/, plan_lines)
    assert_no_match(/O ícone deste Brain, hoje/, plan_lines)

    run = switch!
    assert_equal [ "feito", "Este Brain estava sem ícone, e a troca fez um para ele." ], names_step(run)
    assert_equal [ "Brain", [ "Applications/Brain.app" ], false, nil ], [ called, icons, *standing.then { [ it.incomplete?, it.icon_words ] } ]
    assert_match(/Sai o ícone que a troca fez para este Brain/, way_back_lines)
    assert_no_match(/O ícone deste Brain volta/, way_back_lines)
    go_back!
    assert_equal [ before, "returned", false ], [ @machine.names, standing.state, standing.way_back? ]
  end

  test "with no icon of this Brain's and somebody else's called Brain, the one that is made is Brain 3" do
    ours.each { FileUtils.rm_rf(it) }
    @machine.install_icon("Brain", id: nil, into: home.join("Applications"))
    FileUtils.mv(home.join("System/Applications/Brain.app"), home.join("System/Applications/Segundo Cérebro.app"))
    before = @machine.names
    assert_match(/faz um para este Brain, chamado “Brain 3”/, plan_lines)
    switch!
    assert_equal [ "Brain 3", [ "Applications/Brain 3.app", "Applications/Brain.app" ] ], [ called, icons ]
    go_back!
    assert_equal before, @machine.names
  end

  test "with no icon of this Brain's and the window that a browser installed, none is made and he reads what opens it" do
    [ [ :chrome, "Brain 3" ], [ :safari, "Brain 3" ], [ :safari, "Brain" ] ].each do |browser, name|
      install_brain2
      ours.each { FileUtils.rm_rf(it) }
      window = @machine.install_window(browser, name:)
      said = /Este Brain não tem ícone próprio neste computador, e a troca não faz outro: quem o abre é a janela que você instalou pelo navegador/
      assert_match(said, plan_lines, browser)
      assert_no_match(/faz um para este Brain|O ícone deste Brain, hoje/, plan_lines)

      state, message = names_step(switch!)
      assert_equal [ "feito", "Brain", false ], [ state, called, standing.incomplete? ], [ browser, name ].join(" ")
      assert_match(said, message)
      assert_match(said, standing.icon_words)
      assert_empty ours
      go_back!
      assert_equal [ [], true ], [ ours, window.exist? ], browser
    end
  end

  test "an icon he took away with no Brain 2's to leave, or that he takes away after the switch, is not made again, and he reads it" do
    ours.each { FileUtils.rm_rf(it) }
    FileUtils.rm_rf(home.join("System/Applications/Brain.app"))
    said = /Este Brain não tem ícone neste computador: abra-o pelo navegador ou pelo comando “brain3”/
    assert_match(said, plan_lines)
    state, message = names_step(switch!)
    assert_equal [ "feito", "Brain", [] ], [ state, called, icons ]
    [ message, standing.icon_words ].each { assert_match(said, it) }
    assert_not_predicate standing, :incomplete?
    go_back!

    install_brain2
    ours.each { FileUtils.rm_rf(it) }
    switch!
    FileUtils.rm_rf(home.join("Applications/Brain.app"))
    assert_equal false, standing.incomplete?
    assert_match(said, standing.icon_words)
    go_back!
    assert_equal [ [ "System/Applications/Brain.app" ], false ], [ icons, Brain2::Aside.current.owes? ]
  end

  test "an icon with a name he gave it keeps it, and is said" do
    ours.first.rename(home.join("Applications/Meu caderno.app"))
    assert_match(/O ícone deste Brain tem o nome que você deu a ele, “Meu caderno”, e fica assim/, plan_lines)
    state, message = names_step(switch!)
    assert_equal [ "feito", [ "Applications/Meu caderno.app" ], false ], [ state, icons, standing.incomplete? ]
    [ message, standing.icon_words ].each { assert_match(/“Meu caderno”/, it) }
    go_back!
    assert_equal [ "Applications/Meu caderno.app", "System/Applications/Brain.app" ], icons
  end

  test "Brain 2's icon stays when this Brain's is gone since his yes, or when the one he read of cannot be made" do
    run = start_switch
    ours.each { FileUtils.rm_rf(it) }
    assert_match(/Este Brain está sem ícone agora, e por isso o do Brain 2 ficou no lugar.*continua a se chamar “Brain 3”/, names_message(switch!(run)))
    assert_equal [ [ "System/Applications/Brain.app" ], "Brain 3", true ], [ icons, called, standing.incomplete? ]
    switch!
    assert_equal [ "Applications/Brain.app" ], icons
    go_back!

    refuse_moves do
      switch!
      assert_equal [ [ "System/Applications/Brain.app" ], nil ], [ icons, Brain2::Aside.current.own_icon ], "no second one while his is there"
    end
  end

  test "the one that could not be made is said, and is made when he completes the switch" do
    ours.each { FileUtils.rm_rf(it) }
    closed(home.join("Applications")) do
      run = switch!
      assert_equal "aviso", names_step(run).first
      assert_match(/O ícone deste Brain não pôde ser feito agora, e ele está sem nenhum.*“Completar a troca”/, names_message(run))
      assert_equal [ [], true, "Este Brain está sem ícone, e falta fazer o dele." ], [ icons, *standing.then { [ it.incomplete?, it.icon_words ] } ]
    end
    switch!
    assert_equal [ [ "Applications/Brain.app" ], false ], [ icons, standing.incomplete? ]
    go_back!
    assert_equal [ "System/Applications/Brain.app" ], icons
  end

  test "the one that the switch made stays while Brain 2's cannot come back, and goes with the way back that brings it" do
    ours.each { FileUtils.rm_rf(it) }
    switch!
    theirs = @machine.install_icon("Brain", id: nil)
    assert_match(/O ícone que a troca fez para este Brain fica por enquanto/, way_back_lines)
    run = go_back!
    assert_match(/O ícone que a troca fez para este Brain fica, para você não ficar sem nenhum/, names_message(run))
    assert_equal [ [ "Applications/Brain 3.app", "System/Applications/Brain.app" ], "returned_short" ], [ icons, standing.state ]
    FileUtils.rm_rf(theirs)
    go_back!
    assert_equal [ [ "System/Applications/Brain.app" ], "returned", false ], [ icons, standing.state, Brain2::Aside.current.owes? ]
  end

  test "the one that the switch made is his for good when Brain 2's is lost, and one the system keeps is said" do
    ours.each { FileUtils.rm_rf(it) }
    switch!
    FileUtils.rm_rf(Brain2::Aside.place.glob("0001/*.kept"))
    go_back!
    assert_equal [ [ "Applications/Brain 3.app" ], false ], [ icons, Brain2::Aside.current.owes? ]

    install_brain2
    ours.each { FileUtils.rm_rf(it) }
    switch!
    closed(home.join("Applications")) do
      assert_match(/O ícone que a troca fez para este Brain continua neste computador: o sistema não deixou tirar/, names_message(go_back!))
      assert_equal [ "returned_short", {}, [ :icon_undropped ] ], standing.then { [ it.state, it.lost, it.own_owed ] }
      assert_empty Brain2::Aside.current.kept, "nothing of Brain 2's is said to be here"
    end
    go_back!
    assert_equal [ [ "System/Applications/Brain.app" ], "returned" ], [ icons, standing.state ]
  end

  test "an icon he dragged to the system's folder takes the name there, and gives it back" do
    in_system = home.join("System/Applications/Brain 3.app")
    ours.first.rename(in_system)
    before = @machine.picture
    assert_match(/O ícone deste Brain, hoje “Brain 3”, passa a se chamar “Brain”/, plan_lines)
    assert_equal [ "feito", nil ], names_step(switch!)
    assert_equal [ [ "System/Applications/Brain.app" ], false ], [ icons, standing.incomplete? ]
    assert_match(/Volta ao lugar 1 ícone do Brain 2.*O ícone deste Brain volta a se chamar “Brain 3”/m, way_back_lines)
    assert_equal [ "feito", nil ], names_step(go_back!)
    assert_equal before, @machine.picture
  end

  test "an icon in a folder that is closed to this Brain stays Brain 3, and he reads it before, after and on the page" do
    FileUtils.mv(home.join("System/Applications/Brain.app"), home.join("Applications/Brain.app"))
    ours.first.rename(home.join("System/Applications/Brain 3.app"))
    said = /O ícone deste Brain continua “Brain 3”, e abre este Brain: o sistema não deixa o Brain mudar o nome dele na pasta em que está/
    refuse_moves do
      assert_match(said, plan_lines)
      assert_no_match(/passa a se chamar “Brain”\.$/, plan_lines.lines.grep(/O ícone deste Brain/).join)
      state, message = names_step(switch!)
      assert_equal [ "aviso", "Brain", [ "System/Applications/Brain 3.app" ], true ], [ state, called, icons, standing.incomplete? ]
      assert_match(said, message)
      assert_equal [ [ :icon_closed, nil ] ], standing.names.left
    end
    switch!
    assert_equal [ [ "System/Applications/Brain.app" ], false ], [ icons, standing.incomplete? ]

    refuse_moves do
      state, message = names_step(go_back!)
      assert_equal [ "aviso", "Brain 3", [ "Applications/Brain.app", "System/Applications/Brain.app" ] ], [ state, called, icons ]
      assert_match(/O ícone deste Brain continua “Brain”, e abre este Brain, não o Brain 2: o sistema não deixou/, message)
      assert_equal [ "returned_short", {}, [ :icon_closed_back ], true ], standing.then { [ it.state, it.lost, it.own_owed, it.way_back? ] }
      assert_equal "short", events("run_brain2_put_back").last.particulars["outcome"]
    end
    go_back!
    assert_equal [ "returned", false ], standing.then { [ it.state, it.way_back? ] }
  end

  test "an icon whose name he mended himself is said no more" do
    switch!
    icon = home.join("Applications/Brain.app")
    closed(home.join("Applications")) { go_back! }
    assert_equal [ :icon_closed_back ], standing.own_owed
    icon.rename(home.join("Applications/Brain 3.app"))
    assert_equal [ "returned", false ], standing.then { [ it.state, it.way_back? ] }
  end

  test "this Brain's icon in the place of Brain 2's leaves it, and one that cannot is said the same by the page and by the job" do
    switch!
    home.join("Applications/Brain.app").rename(home.join("System/Applications/Brain.app"))
    assert_equal [ "feito", nil ], names_step(go_back!)
    assert_equal [ [ "System/Applications/Brain 3.app", "System/Applications/Brain.app" ], "returned" ], [ icons, standing.state ]

    install_brain2
    switch!
    home.join("Applications/Brain.app").rename(home.join("System/Applications/Brain.app"))
    theirs = @machine.install_icon("Brain 3", id: nil)
    assert_match(/já há outro ícone chamado “Brain 3”, que não é dele.*O ícone “Brain”, do Brain 2, continua guardado aqui: o deste Brain está no lugar dele/m, way_back_lines)
    2.times do
      assert_match(/o deste Brain está no lugar dele, e não pôde sair/, names_message(go_back!))
      assert_equal [ false, %i[ icon_blocked_back icon_ours_there ] ], standing.names_owed.then { [ it.any?, it.left.map(&:first) ] }
    end
    FileUtils.rm_rf(theirs)
    assert_predicate standing.names_owed, :any?
    go_back!
    assert_equal [ [ "System/Applications/Brain 3.app", "System/Applications/Brain.app" ], "returned" ], [ icons, standing.state ]
  end

  test "a command that the switch made and the system does not let go is owed, and is not called Brain 2's" do
    command = home.join(".local/bin/brain").tap(&:delete)
    switch!
    closed(command.dirname) do
      assert_match(/O comando “brain”, que a troca fez para este Brain, continua neste computador/, names_message(go_back!))
      assert_equal [ "returned_short", {}, [ :command_undone ], {}, true ], [ *standing.then { [ it.state, it.lost, it.own_owed ] }, Brain2::Aside.current.kept, standing.way_back? ]
    end
    switch!
    assert_predicate command, :exist?
    go_back!
    assert_equal [ false, "returned" ], [ command.exist?, standing.state ]
  end

  test "a disk that fails once the command is in its place does not forget Brain 2's link" do
    disk, bin = Brain2::Aside.disk, home.join(".local/bin").to_s
    Brain2::Aside.disk = Class.new(SimpleDelegator) { define_method(:dir) { |path| path.to_s == bin ? raise(Errno::EIO) : __getobj__.dir(path) } }.new(disk)
    run = switch!
    assert_equal [ "feito", { "link" => @brain2.join("brain").to_s } ], [ names_step(run).first, Brain2::Aside.current.command ]
    assert_equal "feito", names_step(go_back!).first
    assert_equal [ @before, "returned" ], [ @machine.picture, standing.state ]
  ensure
    Brain2::Aside.disk = disk
  end

  test "an app that takes the place of Brain 2's between the look and the move is not taken" do
    place = home.join("System/Applications/Brain.app")
    run = start_switch
    swap = lambda do |from, to|
      if to.to_s.end_with?("journal.json") && File.read(from).include?("Brain.app.kept")
        FileUtils.rm_rf(place)
        @machine.install_icon("Brain", id: nil)
      else just_before(File, :rename, &swap)
      end
    end
    just_before(File, :rename, &swap)
    message = names_message(switch!(run))
    assert_match(/continua a se chamar “Brain 3”: já há neste computador um ícone chamado “Brain”/, message)
    assert_no_match(/do Brain 2, ficou no lugar/, message)
    assert_equal [ [ "Applications/Brain 3.app", "System/Applications/Brain.app" ], {} ], [ icons, Brain2::Aside.current.icons ]
  end

  test "his folder of apps as a link to the system's counts one icon once" do
    FileUtils.rm_rf(home.join("Applications"))
    home.join("Applications").make_symlink(home.join("System/Applications"))
    Brain::Launcher::Icon.new(@machine.instance, runner: @machine).install
    before = @machine.names
    assert_match(/Sai do lugar 1 ícone do Brain 2/, plan_lines)
    switch!
    assert_equal [ "Brain.app" ], home.join("System/Applications").children.map { it.basename.to_s }
    go_back!
    assert_equal before, @machine.names
  end

  test "neither a command nor a link nor an icon is put over something that is not what was read" do
    computer, path = on_a_mac { Brain2::Computer.new }, home.join(".local/bin/brain")
    path.delete
    path.write("#!/bin/sh\n# dele\n")
    [ -> { computer.put_script(path, "nosso", was: nil) }, -> { computer.put_script(path, "nosso", was: "/outro") }, -> { computer.put_link(path, "/dele", was: nil) },
      -> { computer.put_link(path, "/dele", was: "nosso") } ].each { |put| assert_raises(Brain2::Computer::Refused, &put) }
    assert_equal "#!/bin/sh\n# dele\n", path.read

    one, other = %w[ um.desktop outro.desktop ].map { |name| home.join(name).tap { it.write(name) } }
    assert_equal [ false, "outro.desktop" ], [ computer.move(one.to_s, other.to_s), other.read ]
    assert_empty path.dirname.glob(".*.tmp"), "no draft is left"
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

  # Brain 2's icon in the folder that this Brain's own is in, so the two change places; and none of this Brain's, so the switch makes it.
  FRESH = { "in his folder" => ->(home) { home.join("System/Applications/Brain.app").rename(home.join("Applications/Brain.app")) },
    "made" => ->(home) { FileUtils.rm_rf(home.join("Applications/Brain 3.app")) } }.freeze

  test "a kill in any move of an icon, or inside its delete, can go on and can go back" do
    FRESH.each do |what, change|
      moves = what == "made" ? 2 : 6
      cuts(-> { start_switch }, change, at_least: moves) do |run, where|
        on_a_mac { acting_as(:owner) { run.resume } }
        switch!(run)
        assert_equal [ [ "Applications/Brain.app" ], "Brain", [], false ], [ icons, called, half, standing.incomplete? ], "#{what}, #{where}"
        go_back!
        assert_equal @here, @machine.names, "#{what}, #{where}"
      end
      cuts(-> { start_switch }, change, at_least: moves) { |_, where| go_back!; assert_equal @here, @machine.names, "#{what}, back from #{where}" }
    end
  end

  test "a kill in any move of an icon of the way back, or inside its delete, can go on and can switch again" do
    FRESH.each do |what, change|
      cuts(-> { switch!; start_back }, change) do |run, where|
        on_a_mac { acting_as(:owner) { run.resume } }
        go_back!(run)
        assert_equal [ @here, "returned", false ], [ @machine.names, standing.state, Brain2::Aside.current.owes? ], "#{what}, #{where}"
      end
      cuts(-> { switch!; start_back }, change) do |_, where|
        switch!
        assert_equal [ [ "Applications/Brain.app" ], "Brain", [] ], [ icons, called, half ], "#{what}, #{where}"
        go_back!
        assert_equal @here, @machine.names, "#{what}, #{where}"
      end
    end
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

  test "on Linux the same holds for an icon he took away, a window that a browser installed, one on his desktop and one in a closed folder" do
    linux("linux") do |menu, desktop|
      menu.join("brain3.desktop").delete
      assert_match(/a troca faz um para este Brain, chamado “Brain”/, linux_plan)
      assert_equal "Este Brain estava sem ícone, e a troca fez um para ele.", linux_switch.last
      assert_match(/^Name=Brain$/, menu.join("brain3.desktop").read)
      linux_back
      assert_equal [ %w[ brain.desktop ], %w[ brain.desktop ] ], names_in(menu, desktop)

      # Chrome gives its entry the manifest's name, which after the switch is this one.
      menu.join("chrome-abc-Default.desktop").write("[Desktop Entry]\nName=Brain\nExec=/opt/google/chrome/google-chrome --profile-directory=Default --app-id=abc\n")
      assert_match(/quem o abre é a janela que você instalou pelo navegador/, linux_plan)
      state, message = linux_switch
      assert_equal [ "feito", "Brain", [ "chrome-abc-Default.desktop" ], [] ], [ state, called, *names_in(menu, desktop) ]
      assert_match(/quem o abre é a janela/, message)
      linux_back
      menu.join("chrome-abc-Default.desktop").delete

      Brain::Launcher::Icon.new(@machine.instance("linux"), runner: @machine).install
      menu.join("brain3.desktop").rename(desktop.join("Forno.desktop"))
      desktop.join("Forno.desktop").chmod(0o755)
      assert_equal [ "feito", nil ], linux_switch
      assert_equal [ [], [ "Forno.desktop" ], 0o755 ], [ *names_in(menu, desktop), desktop.join("Forno.desktop").stat.mode & 0o777 ]
      assert_match(/^Name=Brain$/, desktop.join("Forno.desktop").read)
      closed(desktop) do
        state, message = linux_back
        assert_equal "aviso", state
        assert_match(/continua “Brain”, e abre este Brain, não o Brain 2: o sistema não deixou.*O ícone “brain”, do Brain 2, continua guardado aqui/, message)
      end
      linux_back
      assert_match(/^Name=Brain 3$/, desktop.join("Forno.desktop").read)
      closed(desktop) { assert_match(/O ícone deste Brain continua “Brain 3”.*o sistema não deixa/, linux_plan) }
    end
  end

  test "on Linux in his language the desktop is where the system says, and the window's address is no icon" do
    home.join(".config").mkpath
    home.join(".config/user-dirs.dirs").write(%(# gerado\nXDG_DESKTOP_DIR="$HOME/Área de Trabalho"\n))
    linux("linux") do |menu, desktop|
      mesa = home.join("Área de Trabalho").tap(&:mkpath)
      desktop.join("brain.desktop").rename(mesa.join("brain.desktop"))
      menu.join("brain-aaaa.desktop").write("[Desktop Entry]\nName=Brain\nNoDisplay=true\n")
      assert_equal "feito", linux_switch.first
      assert_equal [ [ "brain-aaaa.desktop", "brain3.desktop" ], [] ], names_in(menu, mesa)
      linux_back
      assert_equal [ "brain.desktop" ], names_in(mesa).first
    end
  end

  test "on Windows somebody else's shortcut called Brain keeps the name, and the page goes by what Windows last said" do
    windows("Brain 3" => "Abre o Brain 3", "Brain" => "de outro programa") do
      assert_match(/O app continua a se chamar “Brain 3”: já há neste computador um ícone chamado “Brain”/, linux_plan)
      state, message = linux_switch
      assert_equal [ "aviso", "Brain 3" ], [ state, called ]
      assert_match(/continua a se chamar “Brain 3”/, message)
      standing = Brain2::Switch::Standing.new
      assert_equal [ [ [ :icon_held, nil ] ], true ], [ standing.names.left, standing.incomplete? ], "only Windows knows when it is gone"

      @machine.desktop.delete("Brain")
      assert_equal [ "feito", nil ], linux_switch
      assert_equal [ "Brain", { "Brain" => "Abre o Brain" }, false ], [ called, @machine.desktop, Brain2::Switch::Standing.new.incomplete? ]

      # An older version's install writes its own again, and the next click settles it: the page hears of both.
      @machine.desktop.replace("Brain 3" => "Abre o Brain 3")
      Brain::Launcher::Icon.new(wsl, runner: @machine).windows
      assert_predicate Brain2::Switch::Standing.new, :incomplete?
      Brain::Launcher::Icon.new(wsl, runner: @machine).follow
      assert_not_predicate Brain2::Switch::Standing.new, :incomplete?

      # Somebody else's comes after the switch, and an install meets it.
      @machine.desktop.replace("Brain 3" => "Abre o Brain 3", "Brain" => "de outro programa")
      Brain::Launcher::Icon.new(wsl, runner: @machine).follow
      calls = @machine.calls.size
      standing = Brain2::Switch::Standing.new
      assert_equal [ [ [ :icon_blocked, nil ] ], true, calls ], [ standing.names.left, standing.incomplete?, @machine.calls.size ], "a page does not wait for Windows"
      assert_match(/O ícone deste Brain continua “Brain 3”/, linux_plan)
    end
  end

  test "on Windows with no shortcut of this Brain's one is made, unless a browser's window opens it" do
    windows({}) do
      assert_match(/a troca faz um para este Brain, chamado “Brain”/, linux_plan)
      assert_equal "Este Brain estava sem ícone, e a troca fez um para ele.", linux_switch.last
      assert_equal({ "Brain" => "Abre o Brain" }, @machine.desktop)
      assert_match(/Sai o ícone que a troca fez/, Brain2::Switch.way_back.lines.map(&:to_s).join)
      linux_back
      assert_empty @machine.desktop

      @machine.windows_apps << "Brain 3"
      assert_match(/quem o abre é a janela que você instalou pelo navegador/, linux_plan)
      assert_match(/quem o abre é a janela/, linux_switch.last)
      assert_empty @machine.desktop
    end
  end

  test "on Windows the shortcut that the service cannot reach takes the name at the next click" do
    linux("wsl2") do |menu, _|
      menu.join("brain3.desktop").delete
      @machine.refuse << /powershell/
      @said = linux_plan
      run = Brain2::Switch.start(Brain2::Switch.plan).tap(&:execute_now).reload
      assert_match(/O Brain não consegue ver daqui se há um ícone dele na área de trabalho do Windows/, @said)
      assert_match(/área de trabalho do Windows muda de nome no próximo clique nele/, names_message(run))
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
    def names_step(run) = run.steps.find_by(key: "names").then { [ it.state, it.message ] }
    # This Brain's own icons, in either folder.
    def ours = %w[ Applications System/Applications ].flat_map { home.join(it).glob("*.app") }.select { it.join("Contents/Info.plist").read.include?(Brain::Launcher::Icon::BUNDLE_ID) }
    def events(action) = Event.where(action:)

    # What a kill may leave halfway in either folder of apps.
    def half = home.glob("{,System/}Applications/.*.app.*").map { it.basename.to_s }

    # Each move and delete of an icon, and each time the journal says what became of the one that the switch makes.
    def cuts(start, change, at_least: 6, &)
      only = ->(*paths) { paths.any? { it.to_s.include?("Applications/") } || (paths.last.to_s.end_with?("journal.json") && Brain2::Aside.current&.own_icon) }
      each_cut(start, fresh: -> { change.(home); @here = @machine.names }, only:, at_least:, &)
    end

    # The system keeps the apps of its folder from this program, as macOS may.
    def refuse_moves(&) = closed(home.join("System/Applications"), &)

    def closed(folder)
      folder.chmod(0o555)
      yield
    ensure
      folder.chmod(0o755)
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

    def linux_plan = Brain2::Switch.plan.lines.map(&:to_s).join("\n")
    def linux_switch = names_step(Brain2::Switch.start(Brain2::Switch.plan).tap(&:execute_now).reload)
    def linux_back = names_step(Brain2::Switch.start_back(Brain2::Switch.way_back).tap(&:execute_now).reload)
    def names_in(*places) = places.map { |place| place.children.map { it.basename.to_s }.sort }
    def wsl = Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => Health::Checks.machine.data_dir.to_s }, home:, host_os: "linux", kernel_release: "microsoft")

    # A WSL2 whose Windows answers, with these shortcuts on its desktop.
    def windows(shortcuts)
      linux("wsl2") do |menu, _|
        menu.join("brain3.desktop").delete
        @machine.desktop.replace(shortcuts)
        yield
      end
    end

    # Every file under it, by its place, with its bytes and its mode.
    def whole(place) = place.glob("**/*").select(&:file?).to_h { [ it.relative_path_from(place).to_s, [ it.binread, it.stat.mode ] ] }
end
