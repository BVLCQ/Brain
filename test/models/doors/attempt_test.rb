require "test_helper"
require "turbo/broadcastable/test_helper"

# The door run's record (P6-01b, spec/06 §2): an immutable row, written with its event in one transaction, whose
# verdict comes from reading the agent's answer as data — tolerant of the prose around the document, strict of its
# shape, bounded on agent-controlled text — and never from trusting it. The judgements the runner test does not reach
# from outside: the cap on the answer's scan, a read-back with no content to compare, and what a row refuses to be.
class Doors::AttemptTest < ActiveSupport::TestCase
  include ConnectedAgent, Turbo::Broadcastable::TestHelper

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  CONTENT = "Broa de milho\n".freeze
  PAYLOAD = { "kind" => "drive_file", "title" => "Fornadas", "content" => CONTENT }.freeze

  setup do
    @machine = @harness_machine
    @machine.install_program("claude-code")
    connect_agent
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ drive ]) }
    @drive = DoorSetting.find_by!(door: "drive")
    acting_as(:owner) { @approval = Approval.grant(@drive, via: "ui", payload: PAYLOAD) }
  end

  # The kinds that go in turns have theirs beside them (calendar_test, folder_test).
  test "gives a file's turn and a Doc's the tools of what it does, and the one that trashes only to replace a file" do
    listed = %w[ read_doc update_doc create_file get_file_metadata download_file_content trash_file share_file ].map { "mcp__claude_ai_Google_Drive__#{it}" }
    given = ->(payload, **turn) { Doors::Attempt.tools(listed, payload, **turn).map { it.split("__").last } }
    doc = { "kind" => "drive_doc", "document" => nil, "create_if_gone" => false }

    assert_equal %w[ create_file get_file_metadata download_file_content ], given.(PAYLOAD)
    assert_equal %w[ create_file get_file_metadata download_file_content trash_file ], given.(PAYLOAD, again: true)
    assert_equal %w[ read_doc create_file ], given.(doc)
    assert_equal %w[ read_doc update_doc get_file_metadata ], given.(doc.merge("document" => "1DocDaPadaria_demo"))
    assert_equal %w[ read_doc update_doc create_file get_file_metadata ], given.(doc.merge("document" => "1DocDaPadaria_demo", "create_if_gone" => true))
    assert_raises(ArgumentError) { given.("kind" => "outro") }
  end

  test "writes the row and its event in one transaction, and nothing when the event is refused" do
    result = ok_result(JSON.generate({ "status" => "ok", "file" => { "id" => "F1", "size" => CONTENT.bytesize, "text" => CONTENT } }))

    attempt = nil
    assert_difference -> { Doors::Attempt.count } => 1, -> { Event.where(action: "attempt_succeeded").count } => 1 do
      acting_as(:owner) { attempt = Doors::Attempt.read(result, door: @drive, payload: PAYLOAD, approval: @approval, harness: harnesses(:claude_code), tools: @drive.tools) }
    end
    assert_equal "Doors::Attempt", attempt.events.sole.eventable_type

    # An agent's fact must state where it comes from (Eventable): refused, the row goes with the event.
    assert_no_difference -> { Doors::Attempt.count } do
      acting_as(:agent) { assert_raises(Brain::Error::Validation) { Doors::Attempt.read(result, door: @drive, payload: PAYLOAD, approval: @approval, harness: harnesses(:claude_code), tools: @drive.tools) } }
    end
  end

  # The drawer stays open as it is, so the entry of the approval the door ran under is sent again (#374): with its Desfazer
  # after a run that failed, whose retry runs under it, and with none once a run ended well.
  test "sends its approval's entry again to the pages that are open, as the run left it" do
    entry = ActionView::RecordIdentifier.dom_id(@approval.events.sole)
    sent = ->(&run) { capture_turbo_stream_broadcasts(Event::Broadcastable::STREAM, &run).find { it["action"] == "replace" && it["target"] == entry }.to_html }

    assert_match "/eventos/#{@approval.events.sole.id}/", sent.call { read(ok_result("nada")) }
    spent = sent.call { read_ok }
    assert_match "Não se desfaz: a aprovação já foi usada", spent
    assert_no_match(/<form/, spent)
  end

  test "is never changed once written" do
    attempt = read_ok
    assert attempt.readonly?
    assert_raises(ActiveRecord::ReadOnlyRecord) { attempt.update!(status: "falhou") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { attempt.destroy }
    assert attempt.reload.ok?
  end

  test "refuses a row without a door, a digest, an approval, an agent, a known status or presence, or with a list that is not one" do
    base = { door: "drive", kind: "drive_file", payload_digest: "abc", presence: "owner", status: "ok", harness: harnesses(:claude_code), approval: @approval,
      tools: @drive.tools, report: {}, denials: [], read_back: {} }
    assert Doors::Attempt.new(base).valid?

    { door: nil, kind: nil, payload_digest: nil, presence: "visitante", status: "talvez", harness: nil, approval: nil, tools: "mcp__x", report: [], denials: [ 1 ],
      read_back: [] }.each do |field, value|
      assert_not Doors::Attempt.new(base.merge(field => value)).valid?, "#{field} = #{value.inspect}"
    end
  end

  test "reads no document out of an answer that pads it past the scan's cap, and none out of an invalid encoding" do
    padding = "x" * (Doors::Attempt::SCAN_MAX + 10)
    result = ok_result("#{padding}#{JSON.generate({ "status" => "ok", "file" => { "id" => "F1", "size" => CONTENT.bytesize, "text" => CONTENT } })}")
    attempt = read(result)
    assert attempt.falhou?
    assert_equal I18n.t("doors.agent_run.failures.unreadable"), attempt.message

    attempt = read(ok_result("#{JSON.generate({ "status" => "ok", "file" => { "id" => "F1", "size" => CONTENT.bytesize, "text" => CONTENT } })}\xff\xfe".dup.force_encoding(Encoding::UTF_8)))
    assert attempt.falhou?, "an answer that is not UTF-8 is no answer"
  end

  test "answers falhou when the read-back is not a whole size and a text, or names no file" do
    attempt = read(ok_result(JSON.generate({ "status" => "ok", "file" => { "id" => "F1", "size" => "41128 bytes", "text" => CONTENT } })))
    assert attempt.falhou?, "a size that is not a whole number"
    assert_equal I18n.t("doors.agent_run.failures.no_read_back"), attempt.message

    attempt = read(ok_result(JSON.generate({ "status" => "ok", "file" => { "id" => "F1", "size" => CONTENT.bytesize, "text" => CONTENT.lines } })))
    assert attempt.falhou?, "a text that is not a string"

    attempt = read(ok_result(JSON.generate({ "status" => "ok", "file" => { "size" => CONTENT.bytesize, "text" => CONTENT } })))
    assert attempt.falhou?, "a read-back that names no file is no read-back"
    assert_nil attempt.file_id
    assert_not attempt.retryable?
  end

  private
    def read(result, payload: PAYLOAD)
      acting_as(:owner) { Doors::Attempt.read(result, door: @drive, payload:, approval: @approval, harness: harnesses(:claude_code), tools: @drive.tools) }
    end

    def read_ok
      read(ok_result(JSON.generate({ "status" => "ok", "file" => { "id" => "F1", "size" => CONTENT.bytesize, "text" => CONTENT } })))
    end

    # A session's result whose `text` is the agent's answer (Harness::Session::Result).
    def ok_result(text)
      Harness::Session::Result.new(ok: true, session: SESSION, denials: [], exit_code: 0, timed_out: false, text:)
    end
end
