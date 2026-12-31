require "test_helper"

# The opportunities' folders on his Drive (P6-06a, J-05, spec/06 §7): one at a time, with his yes to that very folder, in person or
# relayed in his words, and out again the same way. What stands there is what his agent read back. The agent and the Drive are fake.
class OpportunityFoldersTest < ActionDispatch::IntegrationTest
  include FakeDrive

  setup :let_agents_bring_all

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE = "OPP-0091"
  NAME = "OPP-0091: Encomendas de Natal por mensagem"

  setup { open_the_drive }

  test "makes the folder with his yes to exactly that, which he reads first, and puts it in the trash with another" do
    ask "make"
    assert_response :unprocessable_content
    assert_match NAME, response.body
    assert_match "a pasta #{ROOT} do seu Drive, pelo agente Claude Code", response.body
    assert_no_match "&quot;kind&quot;", response.body
    assert_empty sends

    accept
    assert_equal [ { "name" => NAME, "parent" => ROOT, "trashed" => false } ], folders.values
    assert_equal [ %w[ get_file_metadata search_files ], %w[ create_file get_file_metadata search_files ], %w[ get_file_metadata search_files ] ], turns.map { it[:allowed].sort }
    assert_equal [ "there", true, false ], shown.values_at("state", "made_by_brain", "unsure")
    assert_equal "O seu agente diz que a pasta está lá.", outcome

    make
    assert_equal [ 1, "O seu agente diz que a pasta está lá." ], [ folders.size, outcome ], "checked, and there"

    ask "remove"
    assert_match "Põe na lixeira do Drive a pasta", response.body
    accept
    assert_empty folders
    assert_equal %w[ get_file_metadata search_files trash_file ], turns[-2][:allowed].sort
    assert_equal [ "none", nil ], shown.values_at("state", "remove")
    assert_equal %w[ door_setting_folder_asked door_setting_folder_asked door_setting_folder_trash_asked ], Event.where("action LIKE 'door_setting_folder%'").order(:id).pluck(:action)
  end

  test "uses a folder that was there, however its name is written, makes no other, and never offers to take it out" do
    [ "OPP-91 encomendas", "opp-0091", "[Done] OPP-0091: outra" ].each do |name|
      drive.replace(ROOT => drive[ROOT])
      id = put(name)
      ask "make"
      accept
      assert_equal [ id ], folders.keys, name
      assert_equal [ "there", false, nil ], shown.values_at("state", "made_by_brain", "remove"), name
      assert_match "Já havia ali uma pasta", outcome
    end

    ask "remove"
    assert_match "só desfaz a pasta que ele mesmo criou", response.body
    assert_no_match "gate[ticket]", response.body
  end

  test "another opportunity's folder is not this one's" do
    put "OPP-0910: outra"
    put "OPP-0091 é um arquivo", file: true
    make
    assert_equal 1, folders.values.count { it["name"] == NAME }
  end

  test "makes none and picks none when there are two" do
    2.times { put "OPP-0091: cópia" }
    make
    assert_equal [ "falhou", 2 ], [ sends.last.status, folders.size ]
    assert_match "mais de uma pasta", outcome
    assert_equal "many", shown["state"]
  end

  test "a cut after the write makes no second folder: taken up again, or on another yes" do
    self.dies = :after
    self.late = true
    make
    self.dies = nil
    assert_equal [ "falhou", 1 ], [ sends.last.status, folders.size ]
    assert_match "não sabe se a pasta foi criada", outcome
    assert shown["unsure"]

    again
    assert_equal I18n.t("doors.folder.sending.unknown"), outcome
    assert_equal [ 1, 1 ], [ folders.size, turns.count { it[:asked]["act"] } ], "not asked for twice under one yes"

    ask "make"
    assert_match "O Brain já pediu esta pasta e não sabe se ela foi criada", response.body
    self.late = false
    accept
    assert_equal 1, folders.size
    assert_equal [ "there", false ], shown.values_at("state", "unsure")
  end

  test "an answer Brain cannot read is no folder, until the look after it finds one" do
    self.mute = true
    make
    assert_equal [ "concluido", "there", false ], [ sends.last.status, *shown.values_at("state", "made_by_brain") ]
  end

  test "an agent that says it made what is not there, or what was there already, is not believed" do
    self.bends = ->(document, asked) { asked["act"] ? { status: "ok", folder: { id: "pasta-inventada-demo", name: asked["name"], parent: ROOT, folder: true, trashed: false } } : document }
    self.late = true
    make
    assert_equal "falhou", sends.last.status
    assert_match "ela não apareceu", outcome
    assert shown["unsure"]

    his = put("Fotos da padaria", parent: "meu-drive-demo")
    self.bends = ->(document, asked) { asked["act"] ? { status: "ok", folder: { id: his, name: "Fotos da padaria", parent: "meu-drive-demo", folder: true, trashed: false } } : document }
    make "OPP-0092"
    assert_empty Doors::Attempt.written_there("opportunity_drive", [ his ])
  end

  test "a look that leaves something out writes nothing" do
    { "o root" => ->(d) { d.merge(root: nil) }, "a pasta raiz na lixeira" => ->(d) { d.deep_merge(root: { trashed: true }) }, "o que contou" => ->(d) { d.merge(found: 3) },
      "um campo" => ->(d) { d.merge(folders: [ { id: "pasta-qualquer-demo", name: "OPP-0091" } ], found: 1) } }.each do |what, bend|
      self.bends = ->(document, asked) { asked["act"] ? document : bend.(document) }
      make
      assert_equal "falhou", sends.last.status, what
      assert_empty folders, what
    end
    assert_equal "none", shown["state"]
  end

  test "his files, his name and his place keep the folder out of the trash" do
    { "Há coisas dentro da pasta" => -> { put "contrato.pdf", parent: made, file: true }, "alguém a mudou" => -> { drive[made]["name"] = "OPP-0091 (minha)" },
      "O agente não conseguiu dizer se a pasta está vazia" => -> { self.bends = ->(document, asked) { asked["act"] ? document : document.merge(folders: document[:folders].map { it.merge(items: nil) }) } },
      "está em outro lugar" => -> { drive[made]["parent"] = "meu-drive-demo" } }.each do |why, change|
      drive.replace(ROOT => drive[ROOT])
      self.bends = nil
      make
      ask "remove"
      change.call
      accept
      assert_match why, outcome
      assert_not drive[made]["trashed"], why
      assert_not_includes turns.last[:allowed], "trash_file", why
    end
  end

  test "what he deleted himself is made again only when he asks, and what he moved is his" do
    make
    drive.delete(made)
    make
    assert_equal [ "concluido", 1 ], [ sends.last.status, folders.size ]

    drive[made]["parent"] = "meu-drive-demo"
    make
    assert_equal [ "falhou", 1 ], [ sends.last.status, folders.size ]
    assert_match "ela é sua", outcome
    assert_equal "moved", shown["state"]
  end

  test "a title, a root or an extension changed after his yes stops it before anything is read" do
    { "mudou" => -> { Opportunities::Opportunity.find_by!(code: CODE).update_columns(title: "Outro nome") }, "O que você aprovou mudou" => -> { drive_door.set_root("outra-pasta-demo") },
      "desligada" => -> { extensions(:opportunity_drive).turn_off } }.each do |why, change|
      ask "make"
      accept run: false
      seen = turns.size
      acting_as(:owner, &change)
      sends.last.execute_now
      assert_match why, outcome
      assert_equal seen, turns.size, why
    end
    assert_empty folders
  end

  test "a yes is refused when the ticket was given for another name, and works once" do
    ask "make"
    ticket = self.ticket
    Opportunities::Opportunity.find_by!(code: CODE).update_columns(title: "Outro nome")
    post "/opportunity_drive/make", params: { code: CODE, gate: { ticket: } }, headers: PAGE
    assert_response :unprocessable_content
    assert_match "Outro nome", response.body

    ticket = self.ticket
    2.times { post "/opportunity_drive/make", params: { code: CODE, gate: { ticket: } }, headers: PAGE }
    assert_equal 1, sends.count
  end

  test "an older yes taken up again does not undo what a later one did" do
    make
    first = sends.last
    ask "remove"
    accept
    first.update_columns(status: "falhou")
    first.steps.sole.update_columns(state: "falhou")
    again first
    assert_match "depois deste", first.reload.steps.sole.message
    assert_empty folders
  end

  test "the Core asks for no folder in doubt without saying so, and puts none in the trash that it did not record" do
    self.dies = :before
    make
    self.dies = nil
    asked = sends.last.arguments["payload"]
    refused = ->(payload) { assert_raises(Brain::Error::Validation) { Doors::Folder::Sending.refuse_unready(drive_door, payload) }.message }

    assert_equal I18n.t("doors.folder.sending.unsure_unshown"), refused.(asked)
    assert_nil Doors::Folder::Sending.refuse_unready(drive_door, asked.merge("unsure" => true))
    assert_equal I18n.t("doors.folder.sending.unrecorded"), refused.(asked.merge("act" => "trash", "folder" => put(NAME)))
  end

  test "a turn adds nothing to what he approved" do
    make
    payload, approval = sends.last.arguments.values_at("payload", "approval")
    assert_raises(ArgumentError) { acting_as(:owner) { Doors::AgentRun.call("opportunity_drive", payload:, approval: Approval.find(approval), rest: payload.merge("folder" => put("Outra"))) } }
    assert_raises(ArgumentError) { acting_as(:owner) { Doors::AgentRun.call("opportunity_drive", payload:, approval: Approval.find(approval), look: true, rest: payload.merge("root" => "outra-pasta-demo")) } }
  end

  test "a send that ended spends its yes, though it wrote nothing, and one that failed does not" do
    put NAME
    make
    approval = Approval.find(sends.last.arguments["approval"])
    assert_equal [ "concluido", 0, false ], [ sends.last.status, turns.count { it[:asked]["act"] }, Approval.active.exists?(approval.id) ]

    self.dies = :before
    make "OPP-0092"
    assert Approval.active.exists?(sends.last.arguments["approval"])
  end

  # What the agent does while he, or somebody else, does something: `during` runs as the turn that writes answers (or each look).
  { "make" => [ "cut_short", 1 ], "remove" => [ "trash_unknown", 0 ] }.each do |act, (words, left)|
    { "a yes he takes back" => -> { Approval.find(sends.last.arguments["approval"]).withdraw }, "a door he shuts" => -> { drive_door.turn_off } }.each do |what, does|
      test "#{what} while the agent carries out a #{act} leaves it said as unknown, and it is not asked for again" do
        make if act == "remove"
        during("act", &does)
        ask act
        accept
        assert_equal [ "falhou", I18n.t(words, scope: "doors.folder.sending"), left ], [ sends.last.status, outcome, folders.size ]

        self.bends = nil
        acting_as(:owner) { drive_door.turn_on } unless drive_door.enabled?
        written = turns.count { it[:asked]["act"] }
        again
        assert_equal written, turns.count { it[:asked]["act"] }
      end
    end

    test "a door he shuts while the agent looks before a #{act} is said as it is, and the same yes still does it" do
      make if act == "remove"
      before = folders.size
      during(nil) { drive_door.turn_off }
      ask act
      accept
      assert_equal [ "falhou", before ], [ sends.last.status, folders.size ]
      assert_match "está fechada", outcome
      assert_not shown["unsure"]

      self.bends = nil
      acting_as(:owner) { drive_door.turn_on }
      again
      assert_equal [ "concluido", left ], [ sends.last.reload.status, folders.size ]
    end

    test "what changed between the look and the write of a #{act} stops the write" do
      make if act == "remove"
      before, wrote = folders.size, turns.count { it[:asked]["act"] }
      during(nil) { drive_door.set_root("outra-pasta-demo") }
      ask act
      accept
      assert_equal [ before, wrote ], [ folders.size, turns.count { it[:asked]["act"] } ]
      assert_match(/O que você aprovou mudou|só desfaz a pasta/, outcome)
    end

    test "a #{act} cut after it wrote says so when what he approved changed since" do
      make if act == "remove"
      self.dies = :after
      ask act
      accept
      self.dies = nil
      sends.last.update_columns(status: "falhou")
      sends.last.steps.sole.update_columns(state: "falhou")
      Opportunities::Opportunity.find_by!(code: CODE).update_columns(title: "Outro nome")
      acting_as(:owner) { extensions(:opportunity_drive).turn_off }
      again
      assert_equal I18n.t(words, scope: "doors.folder.sending"), outcome
    end
  end

  test "an agent that says it put the folder in the trash, and did not, is not believed, and an unreadable look after says nothing is known" do
    make
    during("act") { drive.each_value { it["trashed"] = false } }
    ask "remove"
    accept
    assert_equal [ "falhou", I18n.t("doors.folder.sending.still"), "there" ], [ sends.last.status, outcome, shown["state"] ]

    looks = 0
    self.bends = ->(document, asked) { asked["act"] || (looks += 1) == 1 ? document : { status: "falhou" } }
    ask "remove"
    accept
    assert_equal [ "falhou", I18n.t("doors.folder.sending.trash_unknown"), 0 ], [ sends.last.status, outcome, folders.size ]
  end

  test "a folder he put back after it went is not put in the trash again under the same yes, pressed again or taken up by itself" do
    [ -> { again }, -> { taken_up } ].each do |go_on|
      drive.replace(ROOT => drive[ROOT])
      make
      looks = 0
      self.bends = ->(document, asked) { asked["act"] || (looks += 1) == 1 ? document : { status: "falhou" } }
      ask "remove"
      accept
      self.bends = nil
      assert drive[made]["trashed"]

      drive[made]["trashed"] = false
      wrote = turns.count { it[:asked]["act"] }
      go_on.call
      assert_equal [ "falhou", I18n.t("doors.folder.sending.trash_unknown"), wrote, false ], [ sends.last.status, outcome, turns.count { it[:asked]["act"] }, drive[made]["trashed"] ]

      ask "remove"
      accept
      assert drive[made]["trashed"], "another yes does"
    end
  end

  test "a folder that is not there any more is not made again under the same yes, pressed again or taken up by itself" do
    [ -> { again }, -> { taken_up } ].each do |go_on|
      drive.replace(ROOT => drive[ROOT])
      looks = 0
      self.bends = ->(document, asked) { asked["act"] || (looks += 1) == 1 ? document : { status: "falhou" } }
      make
      self.bends = nil

      drive.delete(made)
      wrote = turns.count { it[:asked]["act"] }
      go_on.call
      assert_equal [ "falhou", wrote, 0 ], [ sends.last.status, turns.count { it[:asked]["act"] }, folders.size ]
      make
    end
  end

  test "an old yes does not go out after a folder was made in another root since, which it never showed" do
    during(nil) { drive_door.turn_off }
    make
    old, self.bends = sends.last, nil
    drive["outra-pasta-demo"] = { "name" => "Outra", "parent" => "meu-drive-demo", "trashed" => false }
    acting_as(:owner) { drive_door.turn_on && drive_door.set_root("outra-pasta-demo") }
    make
    acting_as(:owner) { drive_door.set_root(ROOT) }
    again old
    assert_match "o Brain sabe agora de uma coisa que você não leu", old.reload.steps.sole.message
    assert_equal 1, folders.values.count { it["name"] == NAME }
  end

  test "the folder left in another root is said only when Brain made it" do
    drive["outra-pasta-demo"] = { "name" => "Outra", "parent" => "meu-drive-demo", "trashed" => false }
    put NAME, parent: "outra-pasta-demo"
    acting_as(:owner) { drive_door.set_root("outra-pasta-demo") }
    make
    assert_equal [ "there", false ], shown.values_at("state", "made_by_brain")
    acting_as(:owner) { drive_door.set_root(ROOT) }
    ask "make"
    assert_no_match "de antes", response.body
  end

  test "the root cannot be the folder Brain made for the same opportunity, and he is told before any yes" do
    make
    acting_as(:owner) { drive_door.set_root(made) }
    assert_select_card "[data-folder-note]", /não pode ficar dentro dela mesma/
    assert_select "[data-folder=#{CODE}] button", 0
    assert_select "[data-folder=OPP-0092] button", 1
    ask "make"
    assert_match "é a pasta desta oportunidade", response.body
    assert_no_match "gate[ticket]", response.body
  end

  test "a Brain that came back from a copy, or from Brain 2, says it may not know a folder, until it sees one, and an old yes does not go out without that" do
    during(nil) { drive_door.turn_off }
    make
    old, self.bends = sends.last, nil
    acting_as(:owner) { drive_door.turn_on }
    travel 1.minute
    Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", presence: "system", actor_kind: "system", occurred_on: Current.today, particulars: { "at" => "27/12/2026 10:00" })
    travel 1.minute
    again old
    assert_match "o Brain sabe agora de uma coisa que você não leu", old.reload.steps.sole.message
    assert_empty folders

    ask "make"
    assert_match "voltou de uma cópia de 27/12/2026 10:00", response.body
    accept
    assert_equal [ "concluido", 1 ], [ sends.last.status, folders.size ]
    ask "make"
    assert_no_match "voltou de uma cópia", response.body

    imported_at = Time.current
    Run.create!(kind: Brain2::Import::KIND, status: Run::STATUSES[:succeeded], arguments: { report: { "counts" => {} } }, **Run.last.slice(:presence, :actor_kind))
    ask "make", "OPP-0092"
    assert_match "importado do Brain 2 em #{imported_at.in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")}", response.body

    travel 1.minute
    recent = Opportunities::Opportunity.find_by!(code: "OPP-0092").tap { it.update_columns(created_at: Time.current) }
    ask "make", recent.code
    assert_no_match(/voltou de uma cópia|importado do Brain 2/, response.body, "made here since")
  end

  test "a yes that began before a restore still looks for what it made" do
    self.dies = :after
    self.late = true
    make
    self.dies = self.late = nil
    travel 1.minute
    Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", presence: "system", actor_kind: "system", occurred_on: Current.today, particulars: { "at" => "27/12/2026 10:00" })
    again
    assert_equal [ "concluido", I18n.t("doors.folder.sending.made"), 1 ], [ sends.last.status, outcome, folders.size ]
  end

  test "a file with the code in its name neither stops the look nor is taken for the folder" do
    self.bends = ->(d, asked) { asked["act"] ? d : d.merge(found: d[:found] + 1, folders: d[:folders] + [ { id: "contrato-da-padaria-demo", name: "OPP-0091 contrato.pdf", parent: ROOT, folder: false, trashed: false, items: 0 } ]) }
    make
    assert_equal [ "concluido", "there", true ], [ sends.last.status, *shown.values_at("state", "made_by_brain") ]
  end

  test "the look after asks for the folder just made by its id, which finds it before Drive's search does" do
    self.late = true
    make
    assert_equal [ "concluido", made ], [ sends.last.status, turns.last[:asked]["folder"] ]
    assert_equal [ "there", true ], shown.values_at("state", "made_by_brain")
  end

  test "the agent holds the lock of the send while it works" do
    held = []
    @harness_machine.answer = ->(call) { held << [ call.lock.closed?, Original::MoveLock.held?(Doors::Folder::Sending::LOCK), File.basename(call.lock.path) ]; answer_for(call) }
    make
    assert_equal [ [ false, true, Doors::Folder::Sending::LOCK ] ] * 3, held
    assert_not Original::MoveLock.held?(Doors::Folder::Sending::LOCK)
  end

  test "a send in another root says nothing on this one's card, does not stop one here, and the gate names the folder it left" do
    self.dies = :before
    make
    self.dies = nil
    first = sends.last
    make
    there = made
    acting_as(:owner) { drive_door.set_root("outra-pasta-demo") }
    drive["outra-pasta-demo"] = { "name" => "Outra", "parent" => "meu-drive-demo", "trashed" => false }
    get dev_session_path
    get "/portfolio/pastas"
    assert_select "[data-folder=#{CODE}][data-folder-state=none]"
    assert_select "[data-folder=#{CODE}] [data-folder-last]", 0

    ask "make"
    assert_match "na pasta de oportunidades de antes", response.body
    assert_match there, response.body
    accept
    assert_equal [ "concluido", 2 ], [ sends.last.status, folders.values.count { it["name"] == NAME } ]

    acting_as(:owner) { drive_door.set_root(ROOT) }
    first.update_columns(status: "falhou")
    assert_raises(Run::Failure) { Doors::Folder::Sending.new(first).deliver }.then { assert_match "depois deste", it.message }
    second = sends.second
    assert_not Doors::Folder::Sending.new(second).send(:later?), "the later yes is of another root"
  end

  test "an opportunity that ended with two folders is asked for nothing, and one whose title has nothing to see is refused before his yes" do
    2.times { put "OPP-0091: cópia" }
    make
    assert_select_card "[data-folder-last]", /deixe só uma/
    Opportunities::Opportunity.find_by!(code: CODE).update_columns(status: "entregue")
    assert_select_card "[data-folder-note]", /Ela já terminou, e o Brain deixa todas como estão/
    %w[ button [data-folder-last] ].each { |asks| assert_select "[data-folder=#{CODE}] #{asks}", 0 }

    Opportunities::Opportunity.find_by!(code: "OPP-0092").update_columns(title: "\u200B\u2060")
    assert_select_card "[data-folder-note]", /não tem nada que se leia/, "OPP-0092"
    assert_select "[data-folder=OPP-0092] button", 0
    seen = sends.count
    ask "make", "OPP-0092"
    assert_match "não tem nada que se leia", response.body
    assert_no_match "gate[ticket]", response.body
    assert_equal seen, sends.count
  end

  test "an opportunity that ended with its folder moved, or never known, is asked for nothing either" do
    { "moved" => /está em outro lugar, ou com outro nome\. Ela é sua/, "unsure" => /já terminou, e ele não a pede mais/ }.each do |state, words|
      code = state == "moved" ? CODE : "OPP-0092"
      self.dies = (:before if state == "unsure")
      ask "make", code
      accept
      self.dies = nil
      if state == "moved"
        drive[made]["parent"] = "meu-drive-demo"
        ask "make", code
        accept
      end
      Opportunities::Opportunity.find_by!(code:).update_columns(status: "entregue")
      assert_select_card "[data-folder-note]", words, code
      %w[ button [data-folder-last] ].each { |asks| assert_select "[data-folder=#{code}] #{asks}", 0 }
    end
  end

  test "no folder is made for an opportunity that ended, and no other extension reaches this door" do
    Opportunities::Opportunity.find_by!(code: CODE).update_columns(status: "entregue")
    ask "make"
    assert_match "já terminou", response.body
    assert_empty sends

    assert_equal :door_not_its_own, assert_raises(Brain::Extensions::Refused) { Current.set(actor_kind: "extension", actor_name: "opportunities") { Brain::Extensions::Drive.root("opportunity_drive") } }.reason
  end

  test "takes a relay with his literal words and the digest of what he saw, and no agent alone nor an unattended one" do
    digest = shown.dig("make", "digest")
    { agent: "gate_required", unattended: "forbidden_presence" }.each { |presence, code| assert_equal code, call_as(presence, digest:).dig("error", "code"), presence }
    assert_equal "gate_required", call_as(:agent, digest:, quote: "pode ser").dig("error", "code")
    assert_match "Mostre ao dono", call_as(:agent, digest: "0" * 64, quote: "aprovo").dig("error", "message")
    assert_empty sends

    run = Run.find(call_as(:agent, digest:, quote: "Aprovo").dig("data", "run"))
    run.execute_now
    assert_equal [ "concluido", "Aprovo", 1 ], [ run.reload.status, run.quote, folders.size ]
  end

  test "only he, in person, names the root, with its undo, and what was made in the one before is not this one's" do
    make
    assert_equal "forbidden_presence", call_as(:agent, "root", folder: "outra-pasta-demo").dig("error", "code")
    assert_equal "forbidden_presence", call_as(:agent, "root", folder: "outra-pasta-demo", quote: "aprovo").dig("error", "code")

    get dev_session_path
    post "/opportunity_drive/root", params: { folder: "a pasta da padaria" }, headers: PAGE
    assert_match "não reconheceu uma pasta", response.body
    post "/opportunity_drive/root", params: { folder: "https://drive.google.com/drive/folders/outra-pasta-demo?usp=sharing" }, headers: PAGE
    assert_equal "outra-pasta-demo", drive_door.root
    assert_equal "none", shown["state"]

    changed = Event.where(action: "door_setting_root_changed").last
    %i[ agent relay unattended ].each { |who| assert_raises(Brain::Error::ForbiddenPresence, Brain::Error::GateRequired) { acting_as(who) { changed.undo } } }
    assert_equal "outra-pasta-demo", drive_door.root
    acting_as(:owner) { changed.undo }
    assert_equal ROOT, drive_door.root
    assert_equal "there", shown["state"]
  end

  test "a door shut, or changed since his yes, refuses before he is asked" do
    acting_as(:owner) { drive_door.turn_off }
    ask "make"
    assert_match "está fechada", response.body
    assert_no_match "gate[ticket]", response.body

    acting_as(:owner) { drive_door.turn_on }
    drive_door.update_columns(declaration_fingerprint: "0" * 64)
    ask "make"
    assert_match "mudou desde o seu consentimento", response.body
  end

  test "keeps no name from his Drive, and logs none of his" do
    put "OPP-0091: segredo da padaria"
    log = StringIO.new
    Rails.logger.broadcast_to(sink = ActiveSupport::Logger.new(log))
    make
    acting_as(:owner) { drive_door.set_root("outra-pasta-demo") }
    assert_no_match "segredo", Doors::Attempt.all.map { it.attributes.to_json }.join
    assert_no_match(/segredo|Encomendas de Natal/, log.string.lines.grep_v(/SELECT|INSERT|UPDATE/).join)
  ensure
    Rails.logger.stop_broadcasting_to(sink) if sink
  end

  test "the page has a card for each, in the Core's words, and is gone with the extension" do
    get dev_session_path
    get "/portfolio/pastas"
    assert_select "[data-folder]", 2
    assert_select "[data-folder=#{CODE}] [data-folder-payload]", /Cria a pasta .*Encomendas de Natal por mensagem.*vazia/m
    assert_select "[data-command=drive-folder-make]", 2

    make
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-folders-there] [data-command=drive-folder-remove][aria-keyshortcuts=t]", 1
    assert_select "[data-folder=OPP-0092]", 0

    { "opportunity_drive" => %w[ opportunity_drive ], "opportunities" => %w[ opportunity_drive opportunities ], "google" => %w[ opportunity_drive google ] }.each do |off, also|
      acting_as(:owner) { Extension.find_by!(name: off).turn_off }
      get "/portfolio/pastas"
      assert_response :not_found, off
      assert_empty Extension.on.where(name: also), off
      assert_equal ROOT, DoorSetting.find_by(door: "opportunity_drive").destinations.sole
      acting_as(:owner) { Extension.turn_on("opportunity_drive") }
    end
    assert_equal "there", shown["state"]
  end

  test "off, its page and an opportunity's own there say so, with Ligar, and another code is no page" do
    acting_as(:owner) { extensions(:opportunity_drive).turn_off }
    get dev_session_path
    [ "", "/#{CODE}" ].each do |id|
      get "/portfolio/pastas#{id}"
      assert_response :not_found
      assert_select "[data-extension-off=opportunity_drive] [data-command=extension-turn-on]"
      assert_select "[data-folder]", 0
    end
    %w[ /portfolio/pastas/OPP-0404 /portfolio/pastas/TASK-0901 ].each do |path|
      get path
      assert_response :not_found
      assert_select "[data-extension-off]", 0
    end
  end

  test "with no root he is asked for it first" do
    drive_door.update_columns(destinations: [])
    get dev_session_path
    get "/portfolio/pastas"
    assert_select "[data-empty] [data-command=drive-root]", text: "Escolher a pasta"
    ask "make"
    assert_match "Falta escolher a pasta do Drive", response.body
  end

  private
    def sends = Run.where(kind: "folder_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def made = drive.keys.last { it.start_with?("pasta") } && Doors::Attempt.where(kind: "drive_folder", status: "ok").order(:id).filter_map { it.report["written"]&.sole }.last
    def shown(code = CODE) = OpportunityDrive::ShowFolders.call("code" => code)["folders"].sole
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    def ask(act, code = CODE)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code: }).dup, headers: PAGE
      @act = act
    end

    def accept(run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      sends.last.execute_now if run
    end

    # Does it, as him, as the turn answers: the one that writes (`"act"`), or each look (nil).
    def during(act, &does)
      self.bends = ->(document, asked) { (acting_as(:owner) { instance_exec(&does) } if asked.key?("act") == act.present?); document }
    end

    def assert_select_card(selector, text, code = CODE)
      get dev_session_path
      get "/portfolio/pastas"
      assert_select "[data-folder=#{code}] #{selector}", text
    end

    # The queue comes back to a run that a stop left at work.
    def taken_up
      sends.last.tap { |run| run.update_columns(status: "rodando") && run.steps.sole.update_columns(state: "rodando") }
      Run::ExecutionJob.perform_now(sends.last)
    end

    # He presses Tentar de novo on the run.
    def again(run = sends.last)
      assert acting_as(:owner) { run.reload.retry }
      run.reload.execute_now
    end

    def make(code = CODE)
      ask "make", code
      accept
    end

    def call_as(presence, act = "make", **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        body = { code: CODE, **body } if act == "make"
        post "/opportunity_drive/#{act}.json", params: body.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
