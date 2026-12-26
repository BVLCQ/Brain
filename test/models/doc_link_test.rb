require "test_helper"

# Doc links (K-02, Brain 2's `doc link` and `doc unlink`): playbooks and documents attached to a process or an
# opportunity. A watched one (a playbook or one-pager in Drive) is a `drive-doc` source on Fontes, re-read when the
# document changes (watch.link_playbook).
class DocLinkTest < ActiveSupport::TestCase
  include TaskTestHelper

  PLAYBOOK = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit"

  setup do
    acting_as(:owner) { extensions(:processes).turn_on; extensions(:google).turn_on }
  end

  test "links a document to a process and records it" do
    link = acting_as(:owner) { DocLink.link(target: "proc-91", kind: "planilha", ref: "SRC-0001", title: "Planilha do levain") }

    assert_equal [ "PROC-0091", "planilha", "SRC-0001", "Planilha do levain", false, Date.new(2026, 12, 14) ],
      [ link.target_code, link.kind, link.ref, link.title, link.watch, link.linked_on ]
    event = link.events.sole
    assert_equal [ "doc_linked", "PROC-0091" ], [ event.action, event.particulars.dig("after", "target") ]
    assert_equal [ link ], DocLink.of("PROC-91").to_a
  end

  test "links the same document to a target once, the newer link taking its place" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001") }
    link = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "planilha", ref: "SRC-0001", title: "Planilha") }

    assert_equal [ [ "planilha", "Planilha" ] ], DocLink.of("PROC-0091").map { [ it.kind, it.title ] }
    assert_equal({ "kind" => "outro" }, link.events.last.particulars["before"].slice("kind", "title"))
  end

  test "refuses a kind it does not know, an empty ref, and a target that is not a process or an opportunity it can see" do
    [
      { target: "PROC-0091", kind: "video", ref: "SRC-0001" }, { target: "PROC-0091", kind: "outro", ref: " " },
      { target: "PROC-0091", kind: "outro", ref: "\u2028\u0085\u2029\u202E" },
      { target: "PROC-0404", kind: "outro", ref: "SRC-0001" }, { target: "TASK-0901", kind: "outro", ref: "SRC-0001" },
      { target: "OPP-0091", kind: "outro", ref: "SRC-0001" }
    ].each do |arguments|
      assert_raises(Brain::Error::Validation, arguments.inspect) { acting_as(:owner) { DocLink.link(**arguments) } }
    end
    assert_empty DocLink.all
  end

  test "watches a Drive playbook or one-pager as a drive-doc source on Fontes" do
    link = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: PLAYBOOK, watch: true) }

    assert link.watch
    source = link.watched_source
    assert_equal [ "drive-doc", "1AbCdEfGhIjKlMnOp", true ], [ source.kind, source.key, source.enabled ]
    assert_equal [ link ], DocLink.watched.to_a
    assert_equal "1AbCdEfGhIjKlMnOp", link.events.sole.particulars.dig("after", "watched_doc")
  end

  test "watches only a playbook or a one-pager, and only a document in Drive" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "planilha", ref: PLAYBOOK, watch: true) } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: "SRC-0001", watch: true) } }
    assert_empty Source.all
  end

  test "unlinks a document, and drops its source once no link watches it" do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    first = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: PLAYBOOK, watch: true) }
    second = acting_as(:owner) { DocLink.link(target: "OPP-0092", kind: "one-pager", ref: "1AbCdEfGhIjKlMnOp", watch: true) }
    assert_equal first.watched_source, second.watched_source

    acting_as(:owner) { first.unlink }
    assert_equal [ second ], DocLink.all.to_a
    assert Source.exists?(second.watched_source_id)

    acting_as(:owner) { second.unlink }
    assert_empty DocLink.all
    assert_empty Source.all
    assert_equal %w[ doc_linked doc_linked doc_unlinked doc_unlinked ], Event.where(eventable_type: "DocLink").order(:id).pluck(:action)
    assert_equal "OPP-0092", Event.where(action: "doc_unlinked").last.particulars.dig("before", "target")
  end

  test "makes an agent state the provenance of a link it records" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001") } }
    assert acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001", prov: "observado") }.persisted?
  end

  # -- the source a watched link reads its document by (#71) ----------------------------------------------------------------

  DRIVE_ID = "1AbCdEfGhIjKlMnOp"
  # A Drive id the owner could have typed on Fontes himself (a short name is lowercase).
  LISTED = "1abcdefghijklmnop"

  test "takes the owner's voice to watch: an agent alone and an unattended run change neither the links nor Fontes" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence, system: Brain::Error::GateRequired }.each do |who, refusal|
      error = assert_nothing_recorded { assert_raises(refusal, who.to_s) { acting_as(who) { watch(**provenance_of(who)) } } }
      assert_no_match(/_|translation missing/i, error.message.split(": ", 2).last)
    end
    assert_empty Source.all

    acting_as(:relay) { watch }
    assert_equal DRIVE_ID, Source.sole.key
    assert_equal [ "agent", "pode registrar" ], Source.sole.events.sole.values_at(:presence, :quote)
  end

  test "records the source a link makes, and the one it takes with it, as the source's own changes" do
    acting_as(:owner) { watch }
    source = Source.sole
    added = source.events.sole
    assert_equal [ "source_added", DRIVE_ID, "PROC-0091", nil ],
      [ added.action, added.particulars.dig("source", "key"), added.particulars["link"], added.undoes_event_id ]

    acting_as(:owner) { DocLink.sole.unlink }
    removed = Event.where(action: "source_removed").sole
    assert_equal [ source.id, DRIVE_ID, "PROC-0091" ], [ removed.eventable_id, removed.particulars.dig("source", "key"), removed.particulars["link"] ]
    assert_empty Source.all
    assert_equal [ :undoable, nil ], [ removed.undo_state, added.reload.undo_state ]
  end

  test "never takes a source the owner listed, on any order of link, link again, unlink, undo and redo" do
    source = acting_as(:owner) { Source.add(kind: "drive-doc", key: LISTED) }
    row = source.reload.attributes

    acting_as(:owner) do
      watch(ref: LISTED)
      assert_equal source, DocLink.sole.watched_source
      undo_last_link      # unlinked
      undo_last_link      # linked again (the redo)
      watch(ref: LISTED)  # linked again over itself
      DocLink.link(target: "PROC-0091", kind: "playbook", ref: LISTED) # no longer watched
      undo_last_link      # watched again
      DocLink.sole.unlink
      undo_last_link
      DocLink.sole.unlink
    end

    assert_empty DocLink.all
    assert_equal row, Source.sole.attributes
    assert_equal %w[ source_added ], source.events.pluck(:action), "nothing was done to it"
  end

  test "takes the source a link made with the last link that watched it, on every way out, and brings it back on every way in" do
    acting_as(:owner) { watch }
    source = Source.sole
    acting_as(:owner) { source.revise(enabled: false) }
    ways_out = {
      "unlinking" => -> { DocLink.sole.unlink },
      "linking again unwatched" => -> { DocLink.link(target: "PROC-0091", kind: "outro", ref: PLAYBOOK) }
    }

    ways_out.each do |name, way_out|
      2.times do
        acting_as(:owner, &way_out)
        assert_empty Source.all, name

        acting_as(:owner) { undo_last_link }
        assert_equal [ source.id, DRIVE_ID, false ], Source.sole.then { [ it.id, it.key, it.enabled ] }, "#{name}, undone: the same source, as he left it"
        assert_equal Source.sole, DocLink.sole.watched_source
        assert DocLink.sole.watch
      end
    end
  end

  test "undoes and redoes the first link with its source, however many times" do
    acting_as(:owner) { watch }
    link, source = DocLink.sole.id, Source.sole.id
    first = Event.where(action: "doc_linked").sole

    3.times do
      acting_as(:owner) { first.reload.undo }
      assert_equal [ 0, 0 ], [ DocLink.count, Source.count ]
      acting_as(:owner) { undo_last_link }
      assert_equal [ link, source ], [ DocLink.sole.id, Source.sole.id ]
      assert_equal :undoable, first.reload.undo_state, "the first link stands again, and is undone again"
    end
  end

  test "keeps a source while another link watches it, and one the owner put back by himself after its link went" do
    acting_as(:owner) { extensions(:opportunities).turn_on }
    acting_as(:owner) { watch }
    acting_as(:owner) { DocLink.link(target: "OPP-0092", kind: "one-pager", ref: DRIVE_ID, watch: true) }
    acting_as(:owner) { DocLink.of("PROC-0091").sole.unlink }
    assert_equal DRIVE_ID, Source.sole.key
    acting_as(:owner) { DocLink.sole.unlink }
    assert_empty Source.all

    acting_as(:owner) { Event.where(action: "source_removed").last.undo }
    acting_as(:owner) { watch }
    acting_as(:owner) { DocLink.sole.unlink }
    assert_equal DRIVE_ID, Source.sole.key, "he asked for the source itself, with no link to hold it"
  end

  test "leaves alone a source no event says a link made" do
    Source.create!(kind: "drive-doc", key: DRIVE_ID)
    acting_as(:owner) { watch }
    acting_as(:owner) { DocLink.sole.unlink }

    assert_equal DRIVE_ID, Source.sole.key
  end

  test "keeps a link when the owner takes its source off Fontes, watching nothing, and the undo puts both back" do
    acting_as(:owner) { watch }
    source = Source.sole
    recorded = acting_as(:owner) { source.remove; Current.recorded_event_ids.last(2) }

    assert_empty Source.all
    assert_equal [ false, nil ], DocLink.sole.values_at(:watch, :watched_source_id)
    assert_equal %w[ doc_linked source_removed ], Event.find(recorded).map(&:action)

    acting_as(:owner) { Event.undo_together(Event.find(recorded)) }
    assert_equal [ true, source.id ], DocLink.sole.values_at(:watch, :watched_source_id)
    acting_as(:owner) { DocLink.sole.unlink }
    assert_equal source.id, Source.sole.id, "he asked for the source back, so it is his, and no unlink takes it"

    acting_as(:owner) { watch }
    acting_as(:owner) { Source.sole.events.where(action: "source_added").last.undo }
    assert_equal [ [], false ], [ Source.all.to_a, DocLink.sole.watch ], "the undo of the source's own event is the same act"
  end

  # -- the owner's word (#70: an agent alone never changes back what he decided) ----------------------------------------------

  test "keeps the owner's link and his unlink from an agent alone and an unattended run: the command, the undo and the redo" do
    { false => "SRC-0001", true => PLAYBOOK }.each do |watched, ref|
      %i[ owner relay ].each do |his|
        acting_as(his) { DocLink.link(target: "PROC-0091", kind: "playbook", ref:, watch: watched) }
        assert_kept(ref) { |by| DocLink.sole.unlink(**by) }
        assert_kept(ref) { |by| DocLink.link(target: "PROC-0091", kind: "outro", ref:, **by) }
        assert_kept(ref) { |by| last_link_event.undo(**by) }

        acting_as(his) { last_link_event.undo }
        assert_empty DocLink.all
        assert_kept(ref) { |by| last_link_event.undo(**by) }
        assert_kept(ref) { |by| DocLink.link(target: "proc-91", kind: "playbook", ref:, **by) }

        acting_as(his) { last_link_event.undo }
        acting_as(his) { DocLink.sole.unlink }
        assert_kept(ref) { |by| last_link_event.undo(**by) }
      end
    end
  end

  test "knows the document the owner took off by any address of it, and another one as another" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "playbook", ref: PLAYBOOK).unlink }

    [ DRIVE_ID, "https://drive.google.com/open?id=#{DRIVE_ID}", "https://docs.google.com/document/d/#{DRIVE_ID}/view" ].each do |ref|
      assert_raises(Brain::Error::GateRequired, ref) { acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref:, **provenance_of(:agent)) } }
    end
    assert acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "#{PLAYBOOK}-outro".sub(DRIVE_ID, "#{DRIVE_ID}9"), **provenance_of(:agent)) }
    assert acting_as(:agent) { DocLink.link(target: "PROC-0092", kind: "outro", ref: PLAYBOOK, **provenance_of(:agent)) }, "on another record it is new"
  end

  test "lets an agent and an unattended run change, undo and redo what they linked themselves" do
    %i[ agent unattended ].each do |who|
      by = provenance_of(who)
      acting_as(who) do
        DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001", **by)
        DocLink.link(target: "PROC-0091", kind: "planilha", ref: "SRC-0001", **by)
        last_link_event.undo(**by)
        assert_equal "outro", DocLink.sole.kind
        DocLink.sole.unlink(**by)
        last_link_event.undo(**by)
        DocLink.sole.unlink(**by)
      end
      assert_empty DocLink.all
    end
  end

  test "keeps the owner's source when he undoes only the link's event after taking it off Fontes, and a source he asked back" do
    acting_as(:owner) do
      Source.add(kind: "drive-doc", key: LISTED)
      watch(ref: LISTED)
      Source.sole.remove
      last_link_event.undo
      assert DocLink.sole.watch
      DocLink.sole.unlink
    end
    assert_equal LISTED, Source.sole.key, "he had put it there himself, before any link"

    acting_as(:owner) do
      watch
      Source.find_by!(key: DRIVE_ID).remove
      Event.where(action: "source_removed").last.undo
      DocLink.sole.unlink
      watch
      DocLink.sole.unlink
    end
    assert Source.exists?(key: DRIVE_ID), "he asked for it by itself, with no link watching: it is his"
  end

  test "reads the owner's last word, never an agent's later act on another spelling of the document" do
    view, by = PLAYBOOK.sub("edit", "view"), provenance_of(:agent)
    acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: view, **by) }
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: PLAYBOOK) }
    assert_equal [ PLAYBOOK ], DocLink.pluck(:ref), "one document, one link, as it was last written"
    assert_kept(view) { |provenance| DocLink.standing("PROC-0091", view).unlink(**provenance) }

    acting_as(:owner) { DocLink.sole.unlink }
    assert_nil DocLink.standing("PROC-0091", view)
    assert_kept(view) { |provenance| DocLink.link(target: "PROC-0091", kind: "outro", ref: view, **provenance) }

    # A second row of the document, as an import may bring one: the agent may take it off, which is what the owner
    # wants, but not write on it, and its own unlink says nothing of his.
    second = DocLink.create!(target_code: "PROC-0091", kind: "outro", ref: view, linked_on: Current.today)
    assert_kept(view) { |provenance| DocLink.link(target: "PROC-0091", kind: "planilha", ref: view, **provenance) }
    acting_as(:agent) { second.unlink(**by) }
    assert_kept(PLAYBOOK) { |provenance| DocLink.link(target: "PROC-0091", kind: "outro", ref: PLAYBOOK, **provenance) }
  end

  # Reviewed as one document and not: the second link took the first off the page, and nothing said so (PR #107).
  ALIKE = [
    %w[ https://mail.google.com/mail/u/0/#inbox/FMfcgzQXJWDsKmvPLNdbTRGv https://mail.google.com/mail/u/0/#inbox/FMfcgzQXKDkLmNpQrStVwXzB ],
    %w[ https://keep.google.com/#NOTE/1Y0Nek_bR7dQxWv3mKpLzTgHs https://keep.google.com/#NOTE/1Zq4pTnC-8sVyJf2hGdRwXkMb ],
    %w[ https://padaria.com/a%E7o.pdf https://padaria.com/ao.pdf ],
    %w[ https://a.com.br/documentos/A-12 https://b.com.br/documentos/A-12 ]
  ].freeze

  test "keeps both of two documents that look alike, and lets an agent link one when the owner took the other off" do
    ALIKE.flat_map { [ it, it.reverse ] }.each do |one, other|
      DocLink.transaction(requires_new: true) do
        acting_as(:owner) { [ one, other ].each { DocLink.link(target: "PROC-0091", kind: "outro", ref: it) } }
        assert_equal [ one, other ], DocLink.order(:id).pluck(:ref)

        acting_as(:owner) { DocLink.link(target: "PROC-0092", kind: "outro", ref: one).unlink }
        assert_kept(one) { |by| DocLink.link(target: "PROC-0092", kind: "outro", ref: one, **by) }
        assert acting_as(:agent) { DocLink.link(target: "PROC-0092", kind: "outro", ref: other, **provenance_of(:agent)) }.persisted?, other
        raise ActiveRecord::Rollback
      end
    end
  end

  test "in doubt keeps both links, and asks for the owner's word to link what may be the one he took off" do
    page, fragment = "https://padaria.com/quadro", "https://padaria.com/quadro#pedido-12"
    acting_as(:owner) { [ page, fragment ].each { DocLink.link(target: "PROC-0091", kind: "outro", ref: it) } }
    assert_equal 2, DocLink.count

    acting_as(:owner) { DocLink.find_by!(ref: page).unlink }
    [ page, "#{page}#outro", "www.padaria.com/quadro/", "http://padaria.com/quadro?gclid=1" ].each do |ref|
      assert_kept(ref) { |by| DocLink.link(target: "PROC-0091", kind: "outro", ref:, **by) }
    end
    assert_kept("his other link") { |by| DocLink.find_by!(ref: fragment).unlink(**by) }

    # His link of one of the two does not say he wants the other back.
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "planilha", ref: fragment) }
    assert_kept(page) { |by| DocLink.link(target: "PROC-0091", kind: "outro", ref: page, **by) }
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: page).unlink }
    acting_as(:owner) { last_link_event.undo }
    assert_equal [ fragment, page ].sort, DocLink.pluck(:ref).sort
  end

  # An agent's own link, and a look-alike the owner took off: his word is about the other one.
  test "lets an agent change its own link when what he took off only looks like it, and says why it may not link that one" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://app.padaria.com/#pedido-2") }
    acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://app.padaria.com/#pedido-1", **provenance_of(:agent)) }
    acting_as(:owner) { DocLink.find_by!(ref: "https://app.padaria.com/#pedido-2").unlink }

    acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://app.padaria.com/#pedido-1", title: "Pedido 1", **provenance_of(:agent)) }
    assert_equal "Pedido 1", DocLink.sole.title
    error = assert_raises(Brain::Error::GateRequired) do
      acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://app.padaria.com/#pedido-3", **provenance_of(:agent)) }
    end
    assert_match(/o dono desligou este documento deste registro, ou um que pode ser ele/, error.message)
  end

  # Brain 2's agent linked again what the owner had taken off: the link stands, and he never made it.
  test "says that he took the document off, of a standing link he had taken off before" do
    link = DocLink.create!(target_code: "PROC-0091", kind: "outro", ref: "SRC-0901", linked_on: Current.today)
    { "v2_doc_unlinked" => "owner", "v2_doc_linked" => "agent" }.each do |action, by|
      Event.create!(action:, eventable: link, code: "PROC-0091", occurred_on: Current.today, presence: "owner", actor_kind: "import", actor_name: "brain2_import",
        particulars: { "v2" => { "by" => by, "data" => { "target" => "PROC-0091", "ref" => "SRC-0901" } } })
    end

    error = assert_raises(Brain::Error::GateRequired) do
      acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "planilha", ref: "SRC-0901", **provenance_of(:agent)) }
    end
    assert_match(/o dono desligou/, error.message)
  end

  # He took a page off and linked it again, written another way: his last word on it is the link, for its look-alikes too.
  test "reads his last word on a document whatever way he wrote it each time" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://padaria.com/quadro").unlink }
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://padaria.com/%71uadro") }

    assert acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://padaria.com/quadro#fim", **provenance_of(:agent)) }.persisted?
  end

  test "asks for his word to link back an Outlook message by another of its hosts" do
    message = "AAMkAGI2TG93AAA0bcdefghijkl"
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "https://outlook.office.com/mail/inbox/id/#{message}").unlink }

    %W[ https://outlook.office365.com/owa/?ItemID=#{message}&exvsurl=1&viewmodel=ReadMessageItem https://outlook.cloud.microsoft/mail/inbox/id/#{message} ].each do |ref|
      assert_kept(ref) { |by| DocLink.link(target: "PROC-0091", kind: "outro", ref:, **by) }
    end
  end

  test "says what a link took the place of, and nothing when it took no other's" do
    acting_as(:owner) do
      assert_nil DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0901", title: "Manual").replaced
      assert_nil DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0901", title: "Manual").replaced, "the same link again took nothing off"

      left = DocLink.link(target: "PROC-0091", kind: "planilha", ref: "src-901").replaced
      assert_equal [ "outro", "SRC-0901", "Manual" ], left.values_at(:kind, :ref, :title)
      assert_equal "Manual · SRC-0901", DocLink.name_of(left)
    end
  end

  test "keeps a watched link the owner asked for, whoever the history says linked it" do
    link = DocLink.create!(target_code: "PROC-0091", kind: "playbook", ref: PLAYBOOK, watch: true, watched_source: Source.create!(kind: "drive-doc", key: "playbook-proc-0091"), linked_on: Current.today)
    Event.create!(action: "v2_doc_linked", eventable: link, code: "PROC-0091", occurred_on: Current.today, presence: "owner", actor_kind: "import", actor_name: "brain2_import",
      particulars: { "v2" => { "by" => "agent", "data" => { "target" => "PROC-0091", "ref" => PLAYBOOK } } })

    assert_kept("watched, and linked by an agent there") { |by| link.unlink(**by) }
    acting_as(:owner) { link.watched_source.remove }
    assert_kept("his own act on the link since") { |by| link.reload.unlink(**by) }
  end

  # The first thing the history says of an imported source is that the owner took it off: something else had put it there.
  test "keeps a source the history first tells of when it left, though only a link brought it back" do
    link = DocLink.create!(target_code: "PROC-0091", kind: "playbook", ref: PLAYBOOK, watch: true, watched_source: Source.create!(kind: "drive-doc", key: DRIVE_ID), linked_on: Current.today)
    acting_as(:owner) { link.watched_source.remove }
    acting_as(:owner) { last_link_event.undo }
    assert_equal "PROC-0091", Event.where(action: "source_added").sole.particulars["link"], "a link brought it back"

    acting_as(:owner) { DocLink.sole.unlink }
    assert_equal DRIVE_ID, Source.sole.key
  end

  test "reads a document by the source that already reads it, under whatever key Brain 2 gave it" do
    imported = Source.create!(kind: "drive-doc", key: "playbook-proc-0091")
    DocLink.create!(target_code: "PROC-0091", kind: "playbook", ref: PLAYBOOK, watch: true, watched_source: imported, linked_on: Current.today)

    acting_as(:owner) { watch(target: "PROC-0092", ref: DRIVE_ID) }
    assert_equal [ imported ], DocLink.watched.map(&:watched_source).uniq, "another record's link of the same document"
    acting_as(:owner) { DocLink.order(:id).each(&:unlink) }
    acting_as(:owner) { watch(ref: PLAYBOOK) }
    assert_equal [ imported ], Source.all.to_a, "unlinked and watched again: no second source"
    assert_equal imported, DocLink.sole.watched_source
    acting_as(:owner) { watch(ref: LISTED) }
    assert_equal [ LISTED, "playbook-proc-0091" ], Source.pluck(:key).sort, "another document has a source of its own"
  end

  test "refuses in words the undo of a source or a link that is gone, never with an error" do
    acting_as(:owner) { DoorSetting.of([ "opportunity_drive" ]).sole.turn_on; watch(ref: LISTED) }
    acting_as(:unattended) { Source.list_for_door("opportunity_drive", kind: "drive-doc", key: LISTED, extension: "opportunity_drive") }
    acting_as(:owner) { Event.where(action: "source_listed").sole.undo }
    assert_empty Source.all

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Event.where(action: "source_added").sole.undo } }
    assert_match(/já não está em Fontes/, error.message)
    { Source => %i[ remove revise ], DocLink => %i[ unlink ] }.each do |model, inverses|
      inverses.each { |inverse| assert_match(/já não está/, assert_raises(Brain::Error::Validation) { model.public_send(inverse, prov: nil, source: nil) }.message) }
    end
  end

  test "names a document with nothing hidden in it" do
    link = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0901", title: "Manual\u200B do\u00AD forno") }
    assert_equal "Manual do forno", link.label
    assert_equal "Manual\u200B do\u00AD forno", link.title, "the title stays as it was written"
  end

  test "keeps the owner's Brain 2 links and unlinks, and leaves an agent's its own" do
    [ [ "owner", "doc.unlinked", "SRC-0901" ], [ "owner", "doc.linked", "SRC-0902" ], [ "agent", "doc.linked", "SRC-0903" ] ].each do |by, type, ref|
      link = DocLink.create!(target_code: "PROC-0091", kind: "outro", ref:, linked_on: Current.today) if type == "doc.linked"
      acting_as(:owner) do
        Event.create!(action: "v2_#{type.tr(".", "_")}", eventable: link, code: "PROC-0091", occurred_on: Current.today, presence: "owner",
          actor_kind: "import", actor_name: "brain2_import", particulars: { "v2" => { "by" => by, "data" => { "target" => "PROC-0091", "ref" => ref } } })
      end
    end
    DocLink.create!(target_code: "PROC-0091", kind: "outro", ref: "SRC-0904", linked_on: Current.today)

    assert_kept("taken off") { |by| DocLink.link(target: "PROC-0091", kind: "outro", ref: "src-901", **by) }
    assert_kept("linked") { |by| DocLink.find_by!(ref: "SRC-0902").unlink(**by) }
    assert_kept("no event says whose") { |by| DocLink.find_by!(ref: "SRC-0904").unlink(**by) }
    acting_as(:agent) { DocLink.find_by!(ref: "SRC-0903").unlink(**provenance_of(:agent)) }
    assert_equal %w[ SRC-0902 SRC-0904 ], DocLink.order(:id).pluck(:ref)
  end

  test "puts a link back with the day it was linked, in its place on the list" do
    acting_as(:owner) { %w[ SRC-0901 SRC-0902 ].each { DocLink.link(target: "PROC-0091", kind: "outro", ref: it) } }
    acting_as(:owner) { DocLink.find_by!(ref: "SRC-0901").unlink }
    travel 3.days do
      acting_as(:owner) { last_link_event.undo }
    end

    assert_equal %w[ SRC-0901 SRC-0902 ], Brain::Extensions::Docs.of("PROC-0091").map(&:ref)
    assert_equal [ Date.new(2026, 12, 14) ], DocLink.distinct.pluck(:linked_on)
  end

  test "takes a document off once, when two calls read the same link" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0901") }
    first, second = DocLink.sole, DocLink.sole

    acting_as(:owner) { first.unlink }
    assert_raises(ActiveRecord::RecordNotFound) { acting_as(:owner) { second.unlink } }
    assert_equal 1, Event.where(action: "doc_unlinked").count
  end

  test "refuses a ref nobody could read, one with a control character, and one longer than a page's address takes" do
    unreadable = [ "\u200B", "\u2060\uFEFF", "\u00AD", "\u200E", "\u{E0041}", "\u3164", "\u2800", "\uFE0F" ]
    [ *unreadable, "SRC\u0000-0901x", "a\nb", "a\u009Bb", "ã" * 1_001 ].each do |ref|
      error = assert_raises(Brain::Error::Validation, ref.dump.first(40)) { acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref:) } }
      assert_no_match(/translation missing/i, error.message)
    end

    assert acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "ã" * 1_000) }
    link = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0901", title: "\u200B\u200E") }
    assert_equal "SRC-0901", link.label, "a title with nothing to read is no name"
  end

  test "needs the record's extension on to unlink, as to link" do
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0901") }
    acting_as(:owner) { extensions(:processes).turn_off }

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { DocLink.sole.unlink } }
    assert_equal 1, DocLink.count
  end

  test "refuses to put back a link whose document was linked again since" do
    old = acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001").tap(&:unlink) }
    acting_as(:owner) { DocLink.link(target: "PROC-0091", kind: "planilha", ref: "SRC-0001") }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Event.where(eventable_id: old.id, action: "doc_unlinked").sole.undo } }
    assert_match(/ligado de novo depois disso/, error.message)
    assert_equal "planilha", DocLink.sole.kind
  end

  private
    def watch(target: "PROC-0091", ref: PLAYBOOK, **by)
      DocLink.link(target:, kind: "playbook", ref:, watch: true, **by)
    end

    def last_link_event
      Event.where(eventable_type: "DocLink").order(:id).last
    end

    def undo_last_link
      last_link_event.undo
    end

    def assert_nothing_recorded
      before = [ DocLink.order(:id).map(&:attributes), Source.order(:id).map(&:attributes), Event.count ]
      yield.tap { assert_equal before, [ DocLink.order(:id).map(&:attributes), Source.order(:id).map(&:attributes), Event.count ] }
    end

    # The act, refused to an agent alone and to an unattended run, with nothing written.
    def assert_kept(what)
      { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
        assert_nothing_recorded { assert_raises(refusal, "#{who}: #{what}") { acting_as(who) { yield provenance_of(who) } } }
      end
    end
end
