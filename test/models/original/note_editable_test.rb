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

  test "keeps the lines at the end of the note, and saves nothing when what the form showed comes back" do
    [ "um\n\n", "um\n\n\n", "\n\num", " um \n", "um\rdois", "um\n \n" ].each do |text|
      note = quick_note(text)
      kept = note.note_text
      [ note.note_shown, note.note_shown.gsub(/\r\n?|\n/, "\r\n"), kept ].each do |sent|
        assert_no_difference("Event.count", text.inspect) { assert_not acting_as(:owner) { note.edit_note(text: sent) } }
      end
      assert_equal kept, note.reload.note_text
    end

    note = quick_note("um\n\n")
    acting_as(:owner) { note.edit_note(text: note.note_shown.sub("um", "dois")) }
    assert_equal "dois\n\n", note.reload.note_text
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

  # Whatever the record, in whatever form its source names the note: an agent read it, and what it wrote rests on the words it read.
  test "is read once anything in Brain rests on it, and neither the edit nor its undo changes it from then on" do
    edit("Segunda versão")
    edited = @note.events.order(:id).last
    code = @note.code
    cites = { prov: "observado", source: code }

    {
      "a task" => -> { Task.open(title: "Pedir o orçamento do forno", **cites) },
      "a decision" => -> { Decision.make(title: "Comprar o forno misto", decided_by: "eu", **cites) },
      "a win" => -> { Win.record(title: "Forno orçado", **cites) },
      "a proposal" => -> { Proposal.propose(kind: "mudar-prazo", summary: "Mudar o prazo", target: tasks(:cardapio), due_on: Date.new(2026, 12, 21), evidence: "ele escreveu", **cites) },
      "its artifact, whatever source that names" => -> { Artifact.write(original: @note, kind: "documento", title: "O forno", prov: "observado", source: "reunião da obra") },
      "a signal, and what rests on it" => -> {
        signal = Evidence.record(kind: "meeting_happened", original: @note, prov: "observado", source: "reunião da obra")
        tasks(:cardapio).close(how: "combinado na reunião", evidence: signal, prov: "observado", source: "reunião da obra")
      },
      "a person" => -> { Person.add(name: "Padeiro Teste", **cites) },
      "an edit of a task" => -> { tasks(:cardapio).edit(title: "Cardápio de Natal", **cites) },
      "a note on a task" => -> { tasks(:cardapio).add_note("ele quer o forno misto", **cites) },
      "its code in small letters" => -> { Task.open(title: "Pedir o orçamento", prov: "observado", source: code.downcase) },
      "its code with a line" => -> { Task.open(title: "Pedir o orçamento", prov: "observado", source: "#{code}, linha 1") },
      "its code after another" => -> { Task.open(title: "Pedir o orçamento", prov: "observado", source: "SRC-0901 e SRC-#{code[/[1-9]\d*/]}") },
      "a fact undone since" => -> { tasks(:cardapio).then { |task| task.add_note("ele quer o forno misto", **cites); task.events.order(:id).last.undo(prov: "observado", source: "engano") } }
    }.each do |what, happens|
      ApplicationRecord.transaction do
        acting_as(:agent, &happens)
        @note.reload

        assert_equal :note_read, @note.note_locked, what
        assert_unchanged(Brain::Error::Validation, /já há registro no Brain que se apoia no texto de #{code}/) { edit("Terceira versão") }
        assert_nil edited.reload.undo_state, what
        assert_unchanged(Brain::Error::Validation, /já há registro no Brain/) { acting_as(:owner) { edited.undo } }
        raise ActiveRecord::Rollback
      end
      @note.reload
    end
  end

  test "is not read by a fact about another original, nor by what he says of the note himself" do
    number = @note.code[/[1-9]\d*/]
    acting_as(:agent) { [ "SRC-#{number}0", "SRC-1#{number}", "PSRC-#{number}", "TASK-0#{number}", "página #{number}" ].each { |source| tasks(:cardapio).add_note("sobre #{source}", prov: "observado", source:) } }
    acting_as(:relay) { @note.edit_note(text: "Trocar por forno misto", prov: "declarado", source: @note.code) }

    assert_nil @note.reload.note_locked
    assert_equal :undoable, @note.events.order(:id).last.undo_state
  end

  test "is read by the draft of the setup it was handed to" do
    run_of Setup::Draft::KIND, status: :failed, arguments: { step: "sobre", originals: [ "SRC-0901", "#{@note.code}0" ] }
    assert_nil @note.note_locked
    run_of Setup::Draft::KIND, status: :failed, arguments: { step: "sobre", originals: [ "SRC-0901", @note.code ] }
    assert_equal :note_read, @note.note_locked
  end

  # Each of them may hold the text there was. Which they are is test/static/run_readers_test.rb's to say.
  test "waits for every kind of run whose agent may read it" do
    Run.kinds.each_value do |kind|
      ApplicationRecord.transaction do
        run_of kind.name, status: :queued
        locked = :note_being_read if kind.reads_originals?
        assert_equal [ locked ], [ @note.note_locked ], kind.name
        raise ActiveRecord::Rollback
      end
    end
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

  # What he sends in the setup comes in by the same door as a note, with the same kind and the same origin.
  test "is no file of his that Brain took for a note, nor a note of Brain 2's" do
    upload = acting_as(:owner) { Original.capture(io: StringIO.new("Notas do forno\n"), filename: "notas-do-forno.md", kind: "notes", source: "configuração") }
    assert_equal %w[ notes enviado ], [ upload.kind, upload.origin ]
    assert_equal :not_a_note, upload.note_locked

    imported = acting_as(:owner) do
      Original.create!(kind: "notes", captured_at: Time.current, sha256: "a" * 64, file: { io: StringIO.new("De antes"), filename: "nota.md" }).tap { it.track_event :captured, prov: "doc", source: "notas/nota.md", particulars: it.state }
    end
    assert_equal [ "enviado", :not_a_note ], [ imported.origin, imported.note_locked ]
  end

  # Atividade asks of up to 300 entries at once.
  test "says what a page of edits offers in as many reads as one of them takes" do
    one = edits_of(@note, 2)
    many = one + 6.times.flat_map { |n| edits_of(quick_note("Nota número #{n}"), 3) }
    asked = { warm: Event.undo_states(many) }
    counts = [ one, many ].map { |events| queries_in { asked[events] = Event.undo_states(events) } }

    assert_equal [ 20, 7 ], [ asked[many].size, asked[many].values.count(:undoable) ]
    assert_equal counts.first + 2 * 6, counts.last, "for each note more, only the file and the text of the one edit it may offer"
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
    assert_empty Original.with_missing_file, "the note has its file; a version before is no document"
    assert_nil @note.events.order(:id).last.undo_state
    assert_unchanged(Brain::Error::Validation, /não está mais na pasta/) { acting_as(:owner) { @note.events.order(:id).last.undo } }

    files = -> { Pathname(ActiveStorage::Blob.service.root).glob("**/*", File::FNM_DOTMATCH).select(&:file?).sort }
    kept = files.call
    @note.define_singleton_method(:track_event) { |*, **| raise "parou no meio" }
    assert_raises(RuntimeError) { edit("Terceira versão") }
    assert_equal [ kept, "Segunda versão\n" ], [ files.call, Original.find(@note.id).note_text ]
  end

  private
    def run_of(kind, status:, arguments: {})
      Run.insert({ kind:, status: Run::STATUSES.fetch(status), arguments:, presence: "owner", actor_kind: "owner", created_at: Time.current, updated_at: Time.current })
    end

    def edits_of(note, count)
      count.times { |n| acting_as(:owner) { note.edit_note(text: "#{note.code} versão #{n} #{SecureRandom.hex(4)}") } }
      note.events.where(action: "original_note_edited").order(:id).to_a
    end

    def queries_in(&)
      count = 0
      ActiveSupport::Notifications.subscribed(->(*, payload) { count += 1 unless payload[:name].in?(%w[ SCHEMA TRANSACTION ]) }, "sql.active_record", &)
      count
    end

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
