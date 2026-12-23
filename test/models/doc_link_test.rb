require "test_helper"

# Doc links (K-02, Brain 2's `doc link` and `doc unlink`): playbooks and documents attached to a process or an
# opportunity. A watched one (a playbook or one-pager in Drive) is a `drive-doc` source on Fontes, re-read when the
# document changes (watch.link_playbook).
class DocLinkTest < ActiveSupport::TestCase
  include TaskTestHelper

  PLAYBOOK = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit"

  setup do
    acting_as(:owner) { extensions(:processes).turn_on }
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
    assert_empty Source.all, "it came back as the link's, as it was"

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
