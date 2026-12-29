require "test_helper"

# Editar a nota (P3-16c): the text changes while no agent has read it, the code and the time stay, no file is written over, and Desfazer
# gives back the very bytes.
class Original::NoteEditableTest < ActiveSupport::TestCase
  include TaskTestHelper, QuickNotes

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    @note = quick_note("Forno a lenha custa 18% menos")
    travel 1.hour
  end

  test "writes the note again under its code, with a name after its first line and the time it arrived" do
    before = @note.attributes.slice("code", "kind", "status", "origin", "captured_at")

    assert edit("Forno misto custa 9% menos\nperguntar ao Caio-demo")
    assert_equal before, @note.reload.attributes.slice(*before.keys)
    assert_equal [ "Forno misto custa 9% menos\nperguntar ao Caio-demo\n", "nota-forno-misto-custa-9-menos-2026-12-18.md" ], [ @note.note_text, @note.file.filename.to_s ]
    assert_predicate @note, :file_whole?
    assert_empty Original.with_missing_file
    assert_equal [ "Forno misto custa 9% menos\nperguntar ao Caio-demo\n" ], Memory::Corpus.new.documents.select { it.id == @note.code }.map(&:content), "the memory is sent the note as it is now"

    event = @note.events.order(:id).last
    assert_equal [ "original_note_edited", "owner" ], [ event.action, event.presence ]
    assert_no_match(/perguntar ao/, event.particulars.to_json, "the history names the files, and copies no text")
  end

  test "keeps every version's file, and undoes and redoes to the very bytes" do
    first = @note.file.download
    edit("Segunda versão")
    edit("Terceira versão")
    two, three = @note.events.where(action: "original_note_edited").order(:id).to_a

    assert_equal [ nil, :undoable ], [ two.undo_state, three.undo_state ]
    redo_of = acting_as(:owner) { three.undo }.sole
    assert_equal "Segunda versão\n", @note.reload.note_text
    acting_as(:owner) { two.reload.undo }
    assert_equal first, @note.reload.file.download
    assert_equal 3, ActiveStorage::Blob.where("key LIKE '2026/12/notes/%'").count { it.service.exist?(it.key) }

    acting_as(:owner) { @note.events.order(:id).last.undo }
    acting_as(:owner) { redo_of.reload.undo }
    assert_equal "Terceira versão\n", @note.reload.note_text
    assert_predicate @note, :file_whole?
  end

  test "keeps what he typed, whatever the characters" do
    text = "Massa\u2028azeda\u2029às 5h\u0085 🥖 \"aspas\" <b>&amp;</b>\ttab"
    edit(text)
    assert_equal "#{text}\n", @note.reload.note_text
    assert_equal text.bytes, @note.file.download.bytes[..-2]
  end

  test "records nothing when nothing changed, the line breaks of a browser included" do
    edit("um\ndois")
    assert_no_difference([ "Event.count", "ActiveStorage::Blob.count" ]) { assert_not edit("um\r\ndois") }
    assert_no_difference("Event.count") { assert_not edit("um\ndois\n") }
  end

  test "changes only in his voice" do
    assert_unchanged(Brain::Error::GateRequired, /é do dono/) { acting_as(:agent) { @note.edit_note(text: "outra", **provenance_of(:agent)) } }
    assert_unchanged(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { @note.edit_note(text: "outra", **provenance_of(:unattended)) } }

    acting_as(:relay) { @note.edit_note(text: "Trocar por forno misto", **provenance_of(:relay)) }
    event = @note.events.order(:id).last
    assert_predicate event, :by_owner?

    assert_no_difference("Event.count") do
      assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { event.undo(**provenance_of(:agent)) } }
      assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { event.undo(**provenance_of(:unattended)) } }
    end
    acting_as(:relay) { event.undo(**provenance_of(:relay)) }
    assert_equal "Forno a lenha custa 18% menos\n", @note.reload.note_text
  end

  test "refuses a blank text, and one over a version he did not see" do
    [ "", " \u2028 ", "\u0085\r\n" ].each { |blank| assert_unchanged(Brain::Error::Validation, /a nota está vazia/) { edit(blank) } }

    seen = @note.note_version
    edit("A da outra aba", read_version: seen)
    assert_unchanged(Brain::Error::Validation, /mudou depois que você abriu/) { edit("A desta aba", read_version: seen) }
    assert edit("A desta aba", read_version: @note.note_version)
  end

  # Each thing that may happen to the note while its form is open, and to the edit he may want to undo.
  test "refuses the edit and its undo once the note is read, processed, discarded or being read" do
    edit("Segunda versão")
    edited = @note.events.order(:id).last

    {
      note_read: -> { write_artifact }, not_a_note: -> { @note.update_columns(kind: "misc") },
      note_not_in_inbox: -> { acting_as(:owner) { @note.discard(reason: "já está no orçamento") } },
      note_being_read: -> { acting_as(:owner) { InboxDump.start_now } },
      note_file_changed: -> { File.write(ActiveStorage::Blob.service.path_for(@note.file.key), "mudada à mão") }
    }.each do |locked, happens|
      ApplicationRecord.transaction do
        happens.call
        @note.reload

        assert_equal locked, @note.note_locked
        assert_unchanged(Brain::Error::Validation) { edit("Terceira versão") }
        assert_nil edited.reload.undo_state, locked
        assert_unchanged(Brain::Error::Validation) { acting_as(:owner) { edited.undo } }
        raise ActiveRecord::Rollback
      end
      @note.reload
    end
  end

  test "is read once a task, a decision or a question names it as its source" do
    acting_as(:agent) { Task.open(title: "Pedir o orçamento do forno", prov: "observado", source: @note.code) }
    assert_equal :note_read, @note.note_locked
  end

  test "locks a note processed after its artifact" do
    write_artifact
    acting_as(:agent) { @note.process(prov: "observado", source: @note.code) }
    assert_equal :note_not_in_inbox, @note.reload.note_locked
  end

  test "is for a note written in Brain, and no file that came in" do
    assert_equal :not_a_note, originals(:manual_forno).note_locked
    assert_unchanged(Brain::Error::Validation, /não é uma nota rápida/) { acting_as(:owner) { originals(:manual_forno).edit_note(text: "outra") } }
  end

  test "never makes two originals of one text, in the edit or in its undo" do
    other = acting_as(:owner) { Original.note(text: "Pesar a farinha") }
    assert_unchanged(Brain::Error::Validation, /já está no Brain como #{other.code}/) { edit("Pesar a farinha") }

    edit("Segunda versão")
    edited = @note.events.order(:id).last
    again = acting_as(:owner) { Original.note(text: "Forno a lenha custa 18% menos") }
    assert_not_equal @note, again, "the text he took out may come in again, as a note of its own"
    assert_nil edited.undo_state
    assert_unchanged(Brain::Error::Validation, /já está no Brain como #{again.code}/) { acting_as(:owner) { edited.undo } }
  end

  test "refuses the undo when the file of the text before is gone, and leaves no file behind a refused edit" do
    first = @note.file.blob
    edit("Segunda versão")
    first.service.delete(first.key)
    assert_nil @note.events.order(:id).last.undo_state
    assert_unchanged(Brain::Error::Validation, /não está mais na pasta/) { acting_as(:owner) { @note.events.order(:id).last.undo } }

    files = -> { Pathname(ActiveStorage::Blob.service.root).glob("**/*", File::FNM_DOTMATCH).select(&:file?).sort }
    kept = files.call
    @note.define_singleton_method(:track_event) { |*, **| raise "parou no meio" }
    assert_raises(RuntimeError) { edit("Terceira versão") }
    assert_equal [ kept, "Segunda versão\n" ], [ files.call, Original.find(@note.id).note_text ]
  end

  private
    def edit(text, **) = acting_as(:owner) { @note.edit_note(text:, **) }

    def write_artifact
      acting_as(:agent) { Artifact.write(original: @note, kind: "documento", title: "O forno", prov: "observado", source: @note.code) }
      @note.reload
    end

    def assert_unchanged(error, words = nil, &)
      state = -> { [ Original.order(:id).pluck(:code, :sha256, :status), Event.count, ActiveStorage::Blob.count, ActiveStorage::Attachment.order(:id).pluck(:id, :blob_id) ] }
      before = state.call
      refusal = assert_raises(error, &)
      assert_match words, refusal.message if words
      assert_equal before, state.call
    end
end
