require "test_helper"
require_relative "../import/import_test_helper"

# What the owner decided on the Core's records, the plan, a person, an area, his profile, a door and an extension, and the
# commands that would take it back (OwnerWordMatrix).
class OwnerWordEachCommandTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix, TaskTestHelper

  PLAYBOOK = "https://docs.google.com/document/d/1AbCdEfGhI/edit"

  setup do
    acting_as(:owner) { %w[ processes opportunities git_repos ].each { Extension.turn_on(it) } }
    IdSequence.claim("WIN-0902") # the fixtures' last, as every win's code is claimed outside a test
  end

  holds_his_word({
    "decisions.supersede" => { "a decision he made" => [
      -> { @made = Decision.make(title: "Abrir às 6h", decided_by: [ "eu" ]) }, -> { { decision_id: @made.code, reason: "abrir às 7h" } } ],
      "a decision he put back in force" => [ -> { undone(decisions(:vespera_natal)) { it.supersede(reason: "mudou", **provenance_of(:agent)) } },
        { decision_id: "DEC-0903", reason: "mudou" } ] },
    "decisions.add" => { "a decision he took out of force" => [
      -> { decisions(:vespera_natal).supersede(reason: "mudou") }, -> { { title: decisions(:vespera_natal).title.upcase, decided_by: [ "eu" ] } } ] },
    "deliveries.record" => { "a win he took out" => [ -> { Win.record(title: "Sementeira à sombra").withdraw }, -> { { title: Event.where(action: "win_withdrawn").order(:id).last.particulars.dig("before", "title").upcase } } ] },
    "deliveries.revise" => { "a result he wrote" => [ -> { wins(:farinha).revise(result: "outra conta") }, { id: "WIN-0901", result: "" } ] },
    "docs.link" => { "a document he took off" => [
      -> { DocLink.link(target: "PROC-0091", kind: "playbook", ref: PLAYBOOK).unlink }, { target: "PROC-0091", kind: "playbook", ref: PLAYBOOK } ] },
    "docs.unlink" => { "a document he linked" => [ -> { DocLink.link(target: "PROC-0091", kind: "playbook", ref: PLAYBOOK) }, { target: "PROC-0091", ref: PLAYBOOK } ] },
    "events.undo" => { "anything he did" => [ -> { tasks(:forno).park }, -> { { event_id: Event.maximum(:id) } } ],
      "an extension he turned off" => [ -> { Extension.find_by!(name: "opportunities").turn_off }, -> { { event_id: Event.maximum(:id) } } ],
      "an extension an agent turned off, and he after it was back" => [
        -> { @off = by_agent { switch(:turn_off) && Event.maximum(:id) }; switch(:turn_on); switch(:turn_off) }, -> { { event_id: Event.maximum(:id) } } ],
      "a win he took out" => [ -> { wins(:farinha).withdraw }, -> { { event_id: Event.maximum(:id) } } ],
      "a win he recorded" => [ -> { Win.record(title: "Forno aceso") }, -> { { event_id: Event.maximum(:id) } } ],
      "a deliverable he added" => [ -> { projects(:reforma).add_deliverable(title: "Pintura") }, -> { { event_id: Event.maximum(:id) } } ],
      "a proposal to his profile that he applied" => [ -> { role_proposed.apply_proposal }, -> { { event_id: Event.maximum(:id) } } ],
      "a text he transcribed" => [ -> { recording.transcribe("Sobre o forno.") }, -> { { event_id: Event.maximum(:id) } } ],
      "a text he took away" => [
        -> { undone(recording) { it.transcribe("Sobre o forno.", **provenance_of(:agent)) } }, -> { { event_id: Event.maximum(:id) } } ],
      "an original he archived" => [ -> { (@original = summarized_original).process }, -> { { event_id: Event.maximum(:id) } } ],
      "an original he discarded" => [ -> { originals(:manual_forno).discard(reason: "repetido") }, -> { { event_id: Event.maximum(:id) } } ],
      "where he put an original" => [ -> { recording.reclassify(kind: "meetings") }, -> { { event_id: Event.maximum(:id) } } ],
      "two people he merged" => [ -> { people(:caio_demo).merge(into: people(:heitor_demo)) }, -> { { event_id: Event.maximum(:id) } } ] },
    "inbox.archive" => { "an original he took back to the inbox" => [
      -> { @original = summarized_original; undone(@original) { it.process(**provenance_of(:agent)) } }, -> { { document_id: @original.code } } ] },
    "inbox.artifact_write" => { "an artifact he took back" => [
      -> { undone(originals(:slack_forno).write_artifact(kind: "conector", title: "Slack", **provenance_of(:agent))) },
      { document_id: "SRC-0904", kind: "conector", title: "Slack: a massa madre" } ] },
    "inbox.discard" => { "an original he brought back" => [
      -> { undone(originals(:manual_forno)) { it.discard(reason: "repetido", **provenance_of(:agent)) } }, { document_id: "SRC-0905", reason: "repetido" } ] },
    "people.alias" => { "a name he took off" => [
      -> { people(:caio_demo).then { it.revise(aliases: [ "Pintor da Obra", "Pintór" ]) && it.revise(aliases: [ "Pintor da Obra" ]) } }, { person_id: "caio-demo", add: [ "Pintor", "Ajudante" ] } ],
      "a name he gave" => [ -> { people(:caio_demo).revise(aliases: [ "Pintor da Obra" ]) }, { person_id: "caio-demo", remove: [ "Pintor da Obra" ] } ] },
    "people.merge" => { "two people he took apart" => [
      -> { people(:caio_demo).merge(into: people(:heitor_demo)); people(:heitor_demo).unmerge("caio-demo") }, { person_id: "caio-demo", into: "heitor-demo" } ] },
    "people.update" => { "a role he changed" => [ -> { people(:caio_demo).then { @role = it.role; it.revise(role: "eletricista") } }, -> { { id: "caio-demo", role: @role } } ] },
    "plan.add_deliverable" => { "a deliverable he cancelled" => [ -> { deliverables(:vitrine_nova).mark("cancelado") }, -> { { project_id: "PROJ-91", title: deliverables(:vitrine_nova).title } } ] },
    "plan.revise_deliverable" => { "a title he changed" => [
      -> { deliverables(:alvenaria).then { @title = it.title; it.revise(title: "Outra") } }, -> { { id: deliverables(:alvenaria).code, title: @title } } ] },
    "plan.set_deliverable" => { "a done mark of his" => [
      -> { deliverables(:alvenaria).mark("feito") }, -> { { deliverable_id: deliverables(:alvenaria).code, state: "cancelado" } } ],
      "a done mark he took back" => [
        -> { undone(deliverables(:alvenaria)) { it.mark("feito", **provenance_of(:agent)) } }, -> { { deliverable_id: deliverables(:alvenaria).code, state: "feito" } } ] },
    "questions.answer" => { "an answer he took back" => [ -> { questions(:empreiteiro).then { it.respond(answer: "caio-demo") && it.retract_answer(reason: "não sei") } },
      { question_id: "ASK-0901", answer: "caio-demo" } ] },
    "questions.applied" => { "a question he dropped after he answered" => [ -> { questions(:farinha_centeio).drop(reason: "não faz mais falta") },
      { question_id: "ASK-0902", how: "feito" }, "validation" ] },
    "questions.ask" => { "a question he dropped" => [
      -> { by_agent { Question.ask(text: "Trocar a lenha?", **PROVENANCE.symbolize_keys) }.drop(reason: "não") }, { text: "trocar a LENHA?" } ] },
    "questions.drop" => { "his answer" => [ -> { questions(:empreiteiro).respond(answer: "caio-demo") }, { question_id: "ASK-0901", reason: "já foi" } ],
      "a question he brought back" => [
        -> { by_agent { questions(:empreiteiro).drop(reason: "não", **provenance_of(:agent)) }; questions(:empreiteiro).reload.reopen(reason: "falta") },
        { question_id: "ASK-0901", reason: "não" } ] },
    "settings.area_update" => { "a name he changed" => [
      -> { areas(:producao).then { @name = it.name; it.revise(name: "Forno") } }, -> { { slug: "producao", name: @name } } ] },
    "settings.door_off" => { "the backup he turned on, which protects him" => [ -> { DoorSetting.new(door: "backup").turn_on }, { door: "backup" } ] },
    "settings.door_on" => { "a door he closed" => [ -> { DoorSetting.new(door: "backup").then { it.turn_on; it.turn_off } }, { door: "backup" } ] },
    "settings.extension_on" => { "an extension he turned off" => [ -> { switch(:turn_off) }, { extension_name: "opportunities" } ] },
    "settings.profile_apply" => { "a proposal he took back after applying" => [ -> { role_proposed.apply_proposal; undone(Profile.current) }, {} ] },
    "settings.profile_discard" => { "a proposal he brought back" => [ -> { role_proposed.discard_proposal; undone(Profile.current) }, {} ] },
    "settings.profile_propose" => { "a change he discarded" => [ -> { role_proposed.discard_proposal }, { role: "padeiro" } ] },
    "settings.profile_update" => { "his own edit" => [ -> { with_profile.revise(role: "dono") }, { role: "sócio" } ] }
  }, acts: %w[ Win Question Artifact Profile Deliverable DocLink Decision Original Person Area Extension DoorSetting ], no_word: {
    "question_replied" => "the thread, as it happened", "question_asked" => "the agent's own work", "question_applied" => "the agent's own work",
    "profile_created" => "irreversible: a profile always has a name", "profile_proposed" => "a change that waits for him", "person_added" => "irreversible: a slug is kept",
    "person_introduced" => "irreversible: a Brain keeps its owner", "person_renamed" => "no command changes how he is called",
    "area_added" => "irreversible: a slug is kept", "extension_removed" => "irreversible; installing again is his gate", "extension_reinstalled" => "irreversible: only he in person installs one", "extension_updated" => "the same, of another version",
    "extension_installed" => "only he in person installs one: InstallationTest",
    "extension_skills_accepted" => "irreversible: he read the text, and only he in person accepts one",
    "extension_reads_accepted" => "irreversible: he saw what it reads, and only he in person accepts it",
    "extension_phone_way_opened" => "only he in person turns one on, and closing it is open to every presence: Phone::WayTest",
    "extension_phone_way_closed" => "a fact: the door opens again by his hand alone",
    "door_setting_root_changed" => "only he in person names a door's folder or undoes that, stricter than this table: OpportunityFoldersTest",
    "door_setting_folder_asked" => "a yes to one send, spent by it, and only his yes sends another", "door_setting_folder_trash_asked" => "the same",
    "door_setting_page_asked" => "the same, to a one-pager", "door_setting_page_sync_asked" => "the same", "door_setting_page_rows_asked" => "the same", "door_setting_page_suggestion_asked" => "the same", "door_setting_page_trash_asked" => "the same",
    "door_setting_copy_asked" => "the same, to the copy of a document", "door_setting_copy_trash_asked" => "the same",
    "door_setting_folder_list_asked" => "the same, to a look inside a folder", "door_setting_folder_close_asked" => "the same, to its trash",
    "door_setting_folder_done_asked" => "the same, to the mark in its name", "door_setting_folder_reopen_asked" => "the same",
    "door_setting_folder_rename_asked" => "the same, to its new name", "door_setting_folder_rename_back_asked" => "the same, to the one of before",
    **%w[ door_setting_closing_put_aside door_setting_closing_brought_back ].index_with("an owner act either way, so no agent alone puts one aside or brings it back: OpportunityClosingsTest"),
    **%w[ door_setting_line_left door_setting_line_brought_back ].index_with("an owner act either way, so no agent alone leaves a line or asks about it again: OpportunityLeftLinesTest"),
    "door_setting_folders_let" => "his yes that stays, given by him in person; taking it back is an owner act, as withdrawing any yes: OpportunityFoldersRoundTest",
    "door_setting_folders_ended" => "Brain's own record that what that yes was to changed: it stands no more either way",
    "door_setting_folder_made" => "Brain's own record of a folder a round made, and no word of his",
    **%w[ extension_egress_allowed extension_egress_closed extension_credential_set extension_credential_cleared ].index_with("only he in person opens an extension's network or gives its key, and closing is the safe side"),
    "original_note_edited" => "an owner act either way, so no agent alone edits what he wrote or puts it back: Original::NoteEditableTest",
    "original_seen" => "a mark that he looked, which inbox.seen records and its undo alone restores; no decision of his is in it",
    "original_unseen" => "the mark's own undo, which puts the original back in the news and takes nothing he decided"
  })

  private
    def with_profile = Profile.current.revise(name: "Você (demo)", role: "sócio")

    def role_proposed
      with_profile
      by_agent { Profile.current.propose(role: "padeiro", **PROVENANCE.symbolize_keys) }
      Profile.current
    end

    def recording = by_agent { Original.capture(io: StringIO.new("um áudio"), filename: "conversa.m4a", **provenance_of(:agent)) }

    def switch(way) = Extension.find_by!(name: "opportunities").public_send(way, prov: "observado", source: "SRC-0001")
end

# What he decided in Brain 2, through a real import: an agent alone and an unattended run take none of it back, and change what
# he never touched.
class OwnerWordFromBrain2Test < ActionDispatch::IntegrationTest
  include ImportTestHelper
  include OwnerWordMatrix

  setup do
    import instance([ owner_added(1), event(2, "area.added", id: "producao", by: "agent", data: { "name" => "Produção" }), event(3, "area.updated", id: "producao", data: { "name" => "Forno" }),
      event(4, "person.added", id: "caio-demo", by: "agent", data: { "name" => "Caio-demo", "relation" => "pintor", "aliases" => [ "Pintor" ] }),
      event(5, "person.updated", id: "caio-demo", data: { "role" => "eletricista", "aliases_add" => [ "Caio-demo pintor" ] }),
      event(6, "decision.made", id: "DEC-0001", data: { "title" => "Abrir às 6h", "decided_by" => [ "voce" ] }),
      event(7, "question.asked", id: "ASK-0001", by: "agent", data: { "text" => "Trocar a lenha?" }), event(8, "question.dropped", id: "ASK-0001", data: { "reason" => "não" }),
      event(9, "process.added", id: "PROC-0001", by: "agent", data: { "title" => "Assar", "area" => "producao" }), event(10, "process.updated", id: "PROC-0001", data: { "io" => "massa", "tools_add" => [ "forno" ] }),
      event(11, "opportunity.added", id: "OPP-0001", by: "agent", data: { "title" => "Vender café", "area" => "producao" }),
      event(12, "opportunity.updated", id: "OPP-0001", data: { "title" => "Vender café coado", "problem" => "fila" }), event(13, "deliverable.updated", id: "PROJ-1.1", data: { "status" => "feito" }) ])
    acting_as(:owner) { %w[ processes opportunities ].each { |name| Extension.turn_on(name) unless Extension.find_by(name:)&.enabled? } }
    Deliverable.find_by(code: "PROJ-1.1")&.update_columns(state: "feito")
  end

  {
    "settings.area_update" => { slug: "producao", name: "Produção" },
    "people.update" => { id: "caio-demo", role: "" }, "people.alias" => { person_id: "caio-demo", remove: [ "Caio-demo pintor" ] },
    "decisions.supersede" => { decision_id: "DEC-0001", reason: "abrir às 7h" }, "questions.ask" => { text: "trocar a LENHA?" },
    "processes.update" => { code: "PROC-0001", io: "" }, "opportunities.rename" => { code: "OPP-0001", title: "Vender café" },
    "opportunities.update" => { code: "OPP-0001", problem: "" }, "plan.set_deliverable" => { deliverable_id: "PROJ-1.1", state: "nao-iniciado" }
  }.each do |command, params|
    test "keeps what he decided there from #{command}" do
      assert_empty %i[ agent unattended relay ].reject { |who| apart { holds?(who, command, params) } }, response&.body
    end
  end

  test "leaves an agent what he never decided there" do
    [ [ "people.update", { id: "caio-demo", relation: "" } ], [ "people.alias", { person_id: "caio-demo", remove: [ "Pintor" ] } ], [ "processes.update", { code: "PROC-0001", pains: [ "calor" ] } ] ].each do |command, params|
      call :agent, command, params
      assert response.parsed_body["ok"], response.body
    end
  end
end
