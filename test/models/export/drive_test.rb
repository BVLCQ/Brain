require "test_helper"

# An export on Google Drive (P6-03d; J-09, ADR-0029): what leaves is what he approved, one Doc keeps its link, and wherever a
# run stops, Brain says what it does not know before anything is sent again.
class Export::DriveTest < ActiveSupport::TestCase
  include DiskFixtures, FakeDocs, UndoVoice

  setup { open_the_drive }

  test "asks for the folder of a link, remembers it for the kind, and refuses what is no folder with nothing written" do
    first = to_drive("Um")
    assert_equal [ FakeDocs::FOLDER_ID, true ], [ first.drive.folder, first.drive.waiting? ]
    assert_equal FakeDocs::FOLDER_ID, exported(first).particulars["drive"]
    assert_equal FakeDocs::FOLDER_ID, export("Dois").drive.folder, "as this kind last went"
    assert_not export("Três", drive: "").drive.asked?
    assert_nil export("Quatro").drive.folder, "none is remembered too"

    [ "https://drive.google.com/drive/my-drive", "https://docs.google.com/document/d/1AbCdEfGhIjKl/edit", "https://drive.google.com.exemplo.demo/drive/folders/1AbCdEfGhIjKl",
      "1AbCdEfGhIjKl", "https://drive.google.com/drive/folders/1AbCdEfGhIjKl\nhttps://exemplo.demo" ].each do |link|
      assert_no_difference(-> { Export.count }) { assert_refused(:drive_link) { export("Cinco", drive: link) } }
    end
    assert_equal 0, runs_of_the_agent, "asking sends nothing"
  end

  test "sends byte for byte what he approved though the goal changed since, and says that it changed" do
    export = to_drive("O forno novo")
    written = text_of(export)
    goals(:sem_sustos).update_columns(title: "Outro nome")
    assert_predicate fresh(export), :changed?
    assert_match "O registro mudou", fresh(export).warnings.sole.to_s

    run = send_it(export)

    assert_equal [ "concluido", 1 ], [ run.status, runs_of_the_agent ]
    assert_equal [ written.chomp, "brain-goal-91", FakeDocs::FOLDER_ID ], [ doc[:text].chomp.chomp, doc[:title], doc[:folder] ]
    assert_predicate fresh(export), :there?
    assert_not fresh(export).waiting?
    assert_equal Approval.digest({ "kind" => "drive_doc", "export" => export.code, "title" => "brain-goal-91", "folder" => FakeDocs::FOLDER_ID, "document" => nil, "expects" => nil, "create_if_gone" => false, "content" => written }),
      EgressEntry.door_runs.sole.payload_digest
    assert_equal %w[ formatting comments suggestions ], Doors::Attempt.sole.read_back["not_compared"]
    assert_not_predicate fresh(export("Mais um", drive: "")), :changed?
  end

  test "does not call the day it is read a change of the goal" do
    export = to_drive("Um")
    travel(3.days) { assert_not_predicate fresh(export), :changed? }
  end

  test "creates one Doc and rewrites it in place, whatever folder he names later" do
    send_it(to_drive("Um"))
    id = docs.keys.sole
    second = to_drive("Dois", drive: "https://drive.google.com/drive/folders/1OutraPasta_demo")
    send_it(second)

    assert_equal [ [ id ], text_of(second).chomp ], [ docs.keys, doc[:text].chomp.chomp ]
    assert_equal "https://docs.google.com/document/d/#{id}/edit", fresh(second).doc.link
    assert_not_predicate fresh(Export.first), :there?
    assert_refused(:drive_there) { approve(second) }
  end

  test "writes nothing over a Doc he edited, says so, and writes only on a new yes" do
    send_it(to_drive("Um"))
    doc.merge!(revision: "a-mão", text: "o que ele escreveu\n")
    second = to_drive("Dois")
    run = send_it(second)

    assert_equal [ "falhou", "o que ele escreveu\n" ], [ run.status, doc[:text] ]
    assert_match "não está como o Brain o deixou", run.steps.sole.message
    assert_match "alguém o editou", fresh(second).warnings.first.to_s
    assert_equal "a-mão", fresh(second).payload["expects"]

    assert_equal "concluido", send_it(second).status
    assert_equal text_of(second).chomp, doc[:text].chomp.chomp
    assert_empty fresh(second).warnings
  end

  test "takes a revision that moved with the same text for no edit" do
    send_it(to_drive("Um"))
    doc[:revision] = "outra"
    second = to_drive("Dois")
    send_it(second)

    assert_empty fresh(second).warnings
    assert_equal "concluido", send_it(second).status
  end

  test "after a restore, says before the yes that a Doc this Brain does not know may be there, until it knows the Doc" do
    export = to_drive("Um")
    assert_empty fresh(export).warnings
    came_back "05/12/2026 03:00"
    came_back "02/12/2026 03:00"
    came_back "09/12/2026 03:00"
    said = "Este Brain voltou de uma cópia de 02/12/2026 03:00. Se você já enviou esta exportação depois dela, há um documento na pasta que o Brain não conhece. Este envio cria outro: olhe a pasta antes."
    assert_equal said, fresh(export).warnings.sole.to_s
    assert_equal said, fresh(to_drive("Dois")).warnings.sole.to_s, "one made since, of a goal that was there before"
    assert_equal [ said ], ReviewQueue.new.items.select { it.kind == "export" }.flat_map(&:notes).map(&:to_s)

    self.dies = :before
    second = to_drive("Três")
    assert_raises(Interrupt) { send_it(second) }
    self.dies = nil
    assert_match "cópia de 02/12/2026", fresh(second).warnings.map(&:to_s).join, "a send that nothing confirms told nothing"

    send_it(third = to_drive("Quatro"))
    assert_equal [], fresh(to_drive("Cinco")).warnings.map(&:to_s), fresh(third).last_words
  end

  test "says it too when the Doc it knew is gone, and not of a Doc that is still the same, nor of a goal newer than the restore" do
    goals(:sem_sustos).update_columns(created_at: 1.month.ago)
    send_it(to_drive("Um"))
    came_back "02/12/2026 03:00"
    second = to_drive("Dois")
    assert_empty fresh(second).warnings, "it is written where it is, at the revision Brain knew"
    doc[:trashed] = true
    send_it(second)
    assert_match "cópia de 02/12/2026", fresh(second).warnings.map(&:to_s).join

    doc[:trashed] = false
    send_it(second)
    doc[:trashed] = true
    send_it(third = to_drive("Três"))
    assert_match "lixeira", fresh(third).warnings.map(&:to_s).join
    assert_no_match(/cópia de/, fresh(third).warnings.map(&:to_s).join, "Brain wrote the Doc since")
  end

  test "in a Brain made from his Brain 2, says that what was sent before the import may be there, and speaks of no copy" do
    export = to_drive("Um")
    came_back "07/12/2026 10:00, importado do Brain 2", import: true
    assert_empty fresh(export).warnings
    Run.create!(kind: Brain2::Import::KIND, status: "concluido", presence: "owner", actor_kind: "owner", arguments: { "report" => {} }, updated_at: Time.zone.local(2026, 12, 7, 10))
    goals(:sem_sustos).update_columns(created_at: Time.zone.local(2026, 12, 7, 9))
    at = Time.zone.local(2026, 12, 7, 10).in_time_zone(Current.zone).strftime("%d/%m/%Y %H:%M")
    said = "Este Brain foi importado do Brain 2 em #{at}. Se você já tinha enviado esta exportação antes disso, pelo Brain 2 ou por outro Brain que estava aqui, há um documento na pasta que este não conhece. Este envio cria outro: olhe a pasta antes."
    assert_equal [ said ], fresh(export).warnings.map(&:to_s)

    came_back "08/12/2026 03:00"
    assert_equal [ "cópia de 08/12/2026", "importado do Brain 2" ], fresh(export).warnings.map { it.to_s[/cópia de [\d\/]+|importado do Brain 2/] }, "both, of a restore since"
    goals(:sem_sustos).update_columns(created_at: 1.minute.from_now)
    assert_empty fresh(export).warnings, "a goal made since"
    goals(:sem_sustos).update_columns(created_at: Time.zone.local(2026, 12, 7, 9))
    send_it(export)
    assert_empty fresh(to_drive("Dois")).warnings
  end

  test "says nothing of it for a goal made after the restore" do
    came_back "02/12/2026 03:00"
    goals(:sem_sustos).update_columns(created_at: 1.minute.from_now)
    assert_empty fresh(to_drive("Um")).warnings
  end

  test "a copy whose date was not written down is said as it is, and a restore that did not go live says nothing" do
    export = to_drive
    Event.create!(action: "restore_rolled_back", eventable_type: "Backup::Restore", presence: "system", actor_kind: "system", occurred_on: Current.today, particulars: { "at" => "01/12/2026 03:00" })
    assert_empty fresh(export).warnings
    came_back "05/12/2026 03:00"
    came_back I18n.t("restores.undated")
    assert_match "voltou de uma cópia de uma data que não ficou anotada. Se", fresh(export).warnings.sole.to_s
  end

  test "makes no second Doc in silence when the first is in the trash, and goes back to it when he restores it" do
    send_it(to_drive("Um"))
    id = docs.keys.sole
    doc[:trashed] = true
    second = to_drive("Dois")
    run = send_it(second)

    assert_equal [ "falhou", [ id ] ], [ run.status, docs.keys ]
    assert_match "lixeira", fresh(second).warnings.sole.to_s
    assert_match(/se ele voltou; se não, um documento novo na pasta/, fresh(second).destination)

    doc[:trashed] = false
    send_it(second)
    assert_equal [ [ id ], text_of(second).chomp ], [ docs.keys, doc[:text].chomp.chomp ]

    doc[:trashed] = true
    third = to_drive("Três")
    2.times { send_it(third) }
    assert_equal 2, docs.size
    assert_predicate fresh(third), :there?
    assert_equal docs.keys.last, fresh(third).doc.id
  end

  { before: 0, after: 1 }.each do |moment, written|
    test "sends once a yes: a run that stopped right #{moment} it wrote is said, and taken up again it writes nothing" do
    export = to_drive("Um")
    self.dies = moment
    run = approve(export)
    assert_raises(Interrupt) { run.execute_now }
    self.dies = nil

    assert_match "nada confirma", fresh(export).warnings.sole.to_s
    assert_match(/depois do envio \d+/, fresh(export).destination)
    before = fresh(export).digest
    assert acting_as(:owner) { run.reload.resume }
    run.execute_now
    assert acting_as(:owner) { run.reload.retry }
    run.execute_now

    assert_equal [ "falhou", written, 1 ], [ run.reload.status, docs.size, runs_of_the_agent ]
    assert_match "aprove de novo", run.steps.sole.message
    assert_equal before, fresh(export).digest
    end
  end

  test "sends nothing more under a yes whose agent said it found no Doc, though what would leave is the same" do
    send_it(to_drive("Um"))
    doc[:trashed] = true
    second = to_drive("Dois").tap { send_it(it) }
    shown = fresh(second).digest
    self.bends = ->(_said) { { status: "falhou", reason: "sumiu" } }
    run = send_it(second)
    assert_equal [ "falhou", 2, shown ], [ run.status, docs.size, fresh(second).digest ]

    assert_no_difference -> { runs_of_the_agent } do
      acting_as(:owner) { run.retry }
      run.execute_now
    end
    assert_equal [ "falhou", 2 ], [ run.reload.status, docs.size ]
    assert_match "já foi tentado com o seu sim", fresh(second).last_words
  end

  test "finds that a rewrite that never answered had arrived, and writes nothing more" do
    send_it(to_drive("Um"))
    second = to_drive("Dois")
    self.dies = :after
    assert_raises(Interrupt) { send_it(second) }
    self.dies = nil
    revision = doc[:revision]

    assert_equal "concluido", send_it(second).status
    assert_equal [ revision, 1 ], [ doc[:revision], docs.size ]
  end

  test "goes on by itself from every stop before the agent started, and after its answer was kept" do
    { before: ->(run) { just_before(Doors::AgentRun, :call) { raise Interrupt }; assert_raises(Interrupt) { run.execute_now } },
      after: ->(run) { just_after(Doors::AgentRun, :call) { raise Interrupt }; assert_raises(Interrupt) { run.execute_now } } }.each.with_index(1) do |(name, stop), sent|
      run = approve(to_drive("Parada #{name}"))
      stop.call(run)
      assert acting_as(:owner) { run.reload.resume }
      run.execute_now
      assert_equal [ "concluido", sent, 1 ], [ run.reload.status, runs_of_the_agent, docs.size ], name.to_s
    end
  end

  test "believes no answer it cannot compare: another Doc, half a text, no revision, an id that is none" do
    send_it(to_drive("Um"))
    { "por outro documento" => ->(it) { it.deep_merge(file: { id: "1OutroDocumento_demo" }) }, "não é o que foi enviado" => ->(it) { it.deep_merge(file: { text: "metade" }) },
      "por inteiro" => ->(it) { it.merge(file: it[:file].except(:revision)) } }.each do |words, bend|
      export = to_drive("Dois #{words}")
      self.bends = bend
      run = send_it(export)
      self.bends = nil

      assert_equal "falhou", run.status, words
      assert_match words, run.steps.sole.message
      assert_equal docs.keys.sole, fresh(export).doc.id, words
      assert_predicate fresh(export).warnings, :any?, words
      2.times { send_it(export) unless fresh(export).there? }
      assert_predicate fresh(export), :there?, words
    end
  end

  test "takes no id that is none for the Doc's, in its link or in what goes out next" do
    self.bends = ->(it) { it.deep_merge(file: { id: "../../x?y=1" }) }
    export = to_drive("Um")

    assert_equal "falhou", send_it(export).status
    assert_nil fresh(export).doc.link
    assert_nil fresh(export).payload["document"]
    assert_match "nada confirma", fresh(export).warnings.sole.to_s
  end

  test "is his yes alone, and a relay's to what he was shown" do
    export = to_drive("Um")
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence, system: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      assert_raises(refusal, who.to_s) { approve(export, as: who, **provenance_of(who)) }
    end
    # Nobody present is told so, whatever else the act lacks.
    assert_raises(Brain::Error::ForbiddenPresence) { approve(export, as: :unattended) }
    assert_empty [ *Approval.all, *export.events.where(action: "export_drive_approved") ]
    seen = fresh(export).digest
    [ nil, "0" * 64 ].each { |digest| assert_refused(:drive_digest) { approve(export, as: :relay, quote: "ok", digest:) } }
    assert_raises(Brain::Error::GateRequired) { approve(export, as: :relay, quote: "pode ir", digest: seen) }
    assert_equal 0, runs_of_the_agent + Run.where(kind: "export_send").count

    run = approve(export, as: :relay, quote: "ok", digest: seen)
    run.execute_now
    assert_equal [ "concluido", "ok" ], [ run.reload.status, Doors::Attempt.sole.events.sole.quote ]
  end

  test "sends nothing once a restore opened after his yes, and keeps a restore from switching while the agent is at it" do
    export = to_drive("Um")
    run = approve(export)
    just_before(Backup::Restore, :unsettled?) { raise Original::MoveLock::Restoring }
    run.execute_now
    assert_equal [ "falhou", 0, I18n.t("exports.refusals.drive_restoring") ], [ run.reload.status, runs_of_the_agent, run.steps.sole.message ]

    held = []
    self.bends = ->(said) { held << held_against_a_restore?; said }
    assert acting_as(:owner) { run.retry }
    run.execute_now
    assert_equal [ "concluido", [ true ], false ], [ run.reload.status, held, held_against_a_restore? ]
  end

  test "refuses before his yes, each with the way on, and sends when it is out of the way" do
    export = to_drive("Um")
    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }
    assert_refused(:drive_closed) { approve(export) }
    acting_as(:owner) { Extension.turn_on("google") }

    place.write("minha versão")
    assert_refused(:drive_file_gone) { approve(export) }
    assert_match "Exporte de novo", fresh(export).trouble
    place.binwrite(Export::Kind.find("goal").markdown(GOAL, on: export.exported_on))

    second = to_drive("Dois")
    assert_refused(:drive_not_standing) { approve(export) }
    run = approve(second)
    assert_equal [ [], "at_work" ], [ Export::Drive.waiting, fresh(second).standing ]
    error = assert_raises(Brain::Error::Validation) { approve(second) }
    assert_match "em andamento", error.message
    run.execute_now
    assert_predicate fresh(second), :there?

    goals(:sem_sustos).update_columns(why: "é" * Harness::Restriction::PROMPT_MAX)
    assert_refused(:drive_too_long) { approve(to_drive) }
  end

  test "sends nothing when he undid the export, or took his yes back, before the run began" do
    { undone: ->(export) { undo(exported(export)) }, withdrawn: ->(export) { acting_as(:owner) { export.reload.approval.withdraw } } }.each do |name, change|
      export = to_drive(name.to_s)
      run = approve(export)
      assert_equal :undoable, Event.undo_states(export.reload.approval.events.to_a).values.sole, "his yes, until it went"
      change.call(export)
      run.execute_now
      assert_equal [ "falhou", 0 ], [ run.reload.status, runs_of_the_agent ], name.to_s
    end
  end

  test "undoes the files though it went to Drive, and then waits for his yes to put the version before in the same Doc" do
    first, second = to_drive("Um").tap { send_it(it) }, to_drive("Dois").tap { send_it(it) }
    undo(exported(second))

    assert_match "# Um", place.read
    assert_equal "still_there", fresh(second).standing
    assert_equal text_of(second).chomp, doc[:text].chomp.chomp, "the undo by itself sends nothing"
    assert_equal [ first ], Export::Drive.waiting
    assert_match "foi desfeita aqui", fresh(first).warnings.map(&:to_s).join

    send_it(first)
    assert_equal [ 1, text_of(first).chomp ], [ docs.size, doc[:text].chomp.chomp ]
    undo(second.events.find_by!(action: "export_undone"))
    assert_equal [ second ], Export::Drive.waiting
    assert_equal :irreversible, Event.undo_states([ second.events.find_by!(action: "export_drive_approved") ]).values.sole
  end

  test "leaves the queue by Não enviar, his alone, and comes back by its undo" do
    export = to_drive("Um")
    assert_equal [ export.code ], ReviewQueue.new(kind: "export").items.map(&:code)
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { export.drop_drive(**provenance_of(:agent)) } }
    acting_as(:owner) { export.reload.drop_drive }
    assert_empty ReviewQueue.new(kind: "export").items
    assert_refused(:drive_not_asked) { approve(export) }
    assert_equal "Esta exportação não está pedida para o Drive.", I18n.t(fresh(export).standing, scope: "exports.show.standing")

    undo(export.events.find_by!(action: "export_drive_dropped"))
    assert_equal [ export.code ], ReviewQueue.new(kind: "export").items.map(&:code)
    undo(exported(export))
    assert_empty ReviewQueue.new(kind: "export").items
  end

  test "sends under the very yes its run was started by, never under another that says the same" do
    export = to_drive("Um")
    self.dies = :before
    assert_raises(Interrupt) { send_it(export) }
    self.dies = nil
    second = approve(export)
    acting_as(:owner) { export.reload.approval.withdraw }
    second.execute_now

    assert_equal [ "falhou", 0, 1 ], [ second.reload.status, docs.size, runs_of_the_agent ]
    assert_match "retirada", second.steps.sole.message
  end

  test "sends nothing by an old run taken up after a newer send that nothing confirms" do
    export = to_drive("Um")
    first = approve(export)
    just_before(Doors::AgentRun, :call) { raise Brain::Error::Validation.new("sem agente", field: "door") }
    first.execute_now
    self.dies = :after
    assert_raises(Interrupt) { send_it(export) }
    self.dies = nil
    assert acting_as(:owner) { first.reload.retry }
    first.execute_now

    assert_equal [ "falhou", 1, 1 ], [ first.reload.status, docs.size, runs_of_the_agent ]
    assert_match "aprove de novo", first.steps.sole.message
  end

  test "does not say that a version is there after a send that nothing confirms, and looks before it writes" do
    first = to_drive("Um").tap { send_it(it) }
    second = to_drive("Dois")
    self.dies = :after
    assert_raises(Interrupt) { send_it(second) }
    self.dies = nil
    undo(exported(second))

    assert_equal [ "waiting", [ first ] ], [ fresh(first).standing, Export::Drive.waiting ]
    assert_equal "unsure", fresh(second).standing
    assert_equal "falhou", send_it(first).status
    assert_equal text_of(second).chomp, doc[:text].chomp.chomp
    assert_equal "concluido", send_it(first).status
    assert_equal [ 1, text_of(first).chomp ], [ docs.size, doc[:text].chomp.chomp ]
  end

  test "keeps the id of a Doc whose text the agent did not read, and only looks next" do
    export = to_drive("Um")
    self.bends = ->(it) { it.merge(file: { id: it[:file][:id] }) }
    send_it(export)
    self.bends = nil

    assert_equal [ docs.keys.sole, nil, false ], fresh(export).payload.values_at("document", "expects", "create_if_gone")
    assert_match "nada confirma", fresh(export).warnings.first.to_s
    2.times { send_it(export) unless fresh(export).there? }
    assert_equal [ 1, true ], [ docs.size, fresh(export).there? ]
  end

  test "looks again when he exports the same text once more, and says how to when he sends one that is there" do
    first = to_drive("Um").tap { send_it(it) }
    doc.merge!(revision: "a-mão", text: "à mão")
    assert_match "exporte de novo", assert_refused(:drive_there) { approve(first) }.message

    again = to_drive("Um")
    assert_equal text_of(first), text_of(again)
    assert_match "já tinha este texto", fresh(again).warnings.sole.to_s
    assert_equal [ "falhou", "à mão" ], [ send_it(again).status, doc[:text] ]
    assert_equal [ "concluido", 1 ], [ send_it(again).status, docs.size ]
    undo(exported(again))
    assert_equal "there", fresh(first).standing, "the same text, so nothing to send"
  end

  test "says before his yes what the door or the agent lacks, each in its own words" do
    export = to_drive("Um")
    door = DoorSetting.find_by!(door: "docs")
    said = ->(words) do
      assert_match words, fresh(export).trouble
      assert_match words, assert_raises(Brain::Error::Validation) { approve(export) }.message
    end

    was = door.declaration_fingerprint
    door.update_columns(declaration_fingerprint: "outra")
    said.("autorize de novo em Portas")
    door.update_columns(declaration_fingerprint: was)
    Harness.of("claude-code").update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    said.("Nenhum agente conectado")
    assert_equal 0, Run.where(kind: "export_send").count
  end

  private
    # What the first start after a restore writes in the database that came (Backup::Restore::Outcome).
    def came_back(at, **more)
      Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", presence: "system", actor_kind: "system", occurred_on: Current.today, particulars: { "at" => at, **more })
    end

    # Whether a restore that opened now would wait: it looks for these locks (Brain::Updater::Restore::Moves).
    def held_against_a_restore? = Original::MoveLock.take(Export::Drive::LOCK).then { it&.release; it.nil? }
end
