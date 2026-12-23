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
    assert_equal "OPP-0092", Event.last.particulars.dig("before", "target")
  end

  test "makes an agent state the provenance of a link it records" do
    assert_raises(Brain::Error::Validation) { acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001") } }
    assert acting_as(:agent) { DocLink.link(target: "PROC-0091", kind: "outro", ref: "SRC-0001", prov: "observado") }.persisted?
  end
end
