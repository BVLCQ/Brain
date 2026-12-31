require "test_helper"

# The pipeline's commands (P4-06; G-01, G-02, G-11 as amended by N-11; spec/07 §2): the inbox the agent processes, the
# snapshots it saves before use, an original's text in slices, the artifact written with its links and the agent's
# transcription in one transaction, and marking an original processed or discarding it. Each is held to every presence:
# the owner, an agent alone, an agent relaying him, an unattended run, and a token that only reads.
class PipelineCommandsTest < ActionDispatch::IntegrationTest
  include DiskFixtures, PdfReading

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze

  # A transcript stored as one line, longer than two slices, with a character of every kind a reader trips on: accents,
  # an emoji (outside the BMP), and the line and paragraph separators and NEL, none of which may break or end it.
  ONE_LINE = ([ "heitor-demo: a fornada das 5h saiu às 5h40, pão-de-mel 🍯 ok" ] * 4_000).join("     \u0085 ").freeze

  # -- inbox.list ---------------------------------------------------------------------------------------------------------

  test "lists the originals that wait for an artifact, the oldest first, with whether there is text or what to do instead" do
    video = acting_as(:owner) { Original.capture(io: StringIO.new("áudio da reunião"), filename: "reuniao-com-caio-demo.m4a", captured_at: Time.utc(2026, 12, 15, 12)) }

    as_token("leitura") { get_json documents_inbox_path }

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal [ "SRC-0905", "SRC-0904", video.code ], data["originals"].pluck("code"), "the inbox without the processed ones, oldest first"
    assert_equal [ "file", "file", nil ], data["originals"].pluck("text")
    assert_equal [ false ] * 3, data["originals"].pluck("to_archive")
    assert_equal [ "documents", "slack", "videos" ], data["originals"].pluck("kind")
    assert_equal "slack-forno-e-farinha", data["originals"].second["key"]
    assert_equal I18n.t("originals.text.transcription", code: video.code, megabytes: 32), data["originals"].last["note"]
    assert_equal 3, data["total"]
    assert_equal "3 originais esperando artefato.", response.parsed_body["summary"]
  end

  test "keeps an original whose artifact is written but never archived in the list, marked to archive, and caps the list where the agent asks" do
    acting_as(:agent) { originals(:slack_forno).write_artifact(kind: "conector", title: "Slack da padaria", prov: "doc") }

    as_token("agente") { get_json documents_inbox_path }
    data = response.parsed_body["data"]
    assert_equal [ [ "SRC-0905", false ], [ "SRC-0904", true ] ], data["originals"].map { it.values_at("code", "to_archive") }
    assert_equal [ 2, 1 ], data.values_at("total", "to_archive")
    assert_equal "1 original esperando artefato. 1 já tem artefato: falta marcá-lo como processado.", response.parsed_body["summary"]

    as_token("agente") { get_json documents_inbox_path, limit: 1 }
    assert_equal [ [ "SRC-0905" ], 2 ], response.parsed_body["data"].then { [ it["originals"].pluck("code"), it["total"] ] }

    acting_as(:agent) { originals(:slack_forno).process(prov: "doc") }
    as_token("agente") { get_json documents_inbox_path }
    assert_equal [ [ "SRC-0905" ], 0 ], response.parsed_body["data"].then { [ it["originals"].pluck("code"), it["to_archive"] ] }

    [ 0, 201, "muitos" ].each do |limit|
      as_token("agente") { get_json documents_inbox_path, limit: }
      assert_response :bad_request, limit.inspect
      assert_equal [ "usage", "limit" ], response.parsed_body["error"].values_at("code", "field")
    end
  end

  test "answers the inbox on the JSON face only, writes nothing for a page's post, and refuses a token with no read scope" do
    sign_in
    get documents_inbox_path
    assert_response :not_acceptable

    assert_no_changes -> { [ Event.count, originals(:manual_forno).reload.status ] } do
      post document_discard_path("SRC-0905"), params: { reason: "pelo formulário" }
    end
    assert_response :unprocessable_content, "the discard now has the owner's face, whose gate opens the dialog"

    Brain::BearerAuth.with_tokens("nada" => { client_id: "x", scopes: [] }) do
      get "#{documents_inbox_path}.json", headers: { "Authorization" => "Bearer nada" }
    end
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
  end

  # -- inbox.extract_text -------------------------------------------------------------------------------------------------

  test "reads a one-line transcript longer than one slice back complete, slice by slice" do
    original = transcribed_video(ONE_LINE)
    assert_operator ONE_LINE.length, :>, 2 * Original::Text::MAX_LIMIT

    slices = []
    offset = 0
    while offset
      as_token("auto-sync") { get_json document_text_path(original), offset:, limit: Original::Text::MAX_LIMIT }
      assert_response :success
      data = response.parsed_body["data"]
      assert_equal [ "extracted", ONE_LINE.length, offset ], data.values_at("source", "total", "offset")
      slices << data["text"]
      offset = data["next_offset"]
    end

    assert_equal 3, slices.size
    assert_equal ONE_LINE, slices.join, "the slices joined are the text, separators and all"
    assert_match "é o fim do texto", response.parsed_body["summary"]
  end

  test "reads a plain-text file whole when nothing was extracted, from any offset, and an empty slice past the end" do
    text = file_fixture("slack-forno-e-farinha.md").read

    as_token("leitura") { get_json document_text_path("SRC-0904") }
    assert_equal [ "file", text, text.length, nil ], response.parsed_body["data"].values_at("source", "text", "total", "next_offset")

    as_token("leitura") { get_json document_text_path("SRC-0904"), offset: 5, limit: 3 }
    assert_equal [ text[5, 3], 8 ], response.parsed_body["data"].values_at("text", "next_offset")

    as_token("leitura") { get_json document_text_path("SRC-0904"), offset: text.length + 10 }
    assert_equal [ "", nil ], response.parsed_body["data"].values_at("text", "next_offset")
  end

  test "says why an original has no text and what to do, as an answer and not an error" do
    video = acting_as(:owner) { Original.capture(io: StringIO.new("vídeo"), filename: "fornada-de-teste.mp4") }
    photo = acting_as(:owner) { Original.capture(io: StringIO.new("foto"), filename: "vitrine.jpg") }

    [ [ video, :transcription ], [ photo, :image ] ].each do |original, reason|
      as_token("agente") { get_json document_text_path(original) }
      assert_response :success
      data = response.parsed_body["data"]
      assert_equal [ nil, "", 0 ], data.values_at("source", "text", "total"), original.code
      assert_equal I18n.t(reason, scope: "originals.text", code: original.code, megabytes: 32), data["note"]
    end
  end

  test "reads a PDF's text in slices, its pages in order, and lists it as a PDF without reading it" do
    pdf = capture_pdf("orcamento-da-reforma.pdf", BakeryPdf.bytes(BakeryPdf::BUDGET))
    broken = capture_pdf("orcamento-quebrado.pdf", BakeryPdf.bytes(BakeryPdf::BUDGET).first(300))

    as_token("leitura") { get_json documents_inbox_path }
    listed = response.parsed_body.dig("data", "originals").index_by { it["code"] }
    assert_equal [ "pdf", nil ], listed[pdf.code].values_at("text", "note")
    assert_equal "pdf", listed[broken.code]["text"], "the list tells from the file's type, and reads no PDF"

    as_token("agente") { get_json document_text_path(pdf) }
    data = response.parsed_body["data"]
    assert_equal [ "pdf", nil, nil ], data.values_at("source", "note", "next_offset")
    assert_match "Forno & Farinha - Orçamento da reforma", data["text"]
    assert_operator data["text"].index("caio-demo pede a aprovação"), :<, data["text"].index("Página 2"), "the pages in order"
    whole = data["text"]

    slices = (0...whole.length).step(17).map do |offset|
      as_token("agente") { get_json document_text_path(pdf), offset:, limit: 17 }
      response.parsed_body.dig("data", "text")
    end
    assert_equal whole, slices.join
  end

  test "answers a scanned PDF with a note to read its pages, and takes the agent's reading of them as its text" do
    scan = capture_pdf("cardapio-escaneado.pdf", BakeryPdf.bytes(BakeryPdf::SCAN))

    as_token("agente") { get_json document_text_path(scan) }
    assert_response :success
    assert_equal [ nil, "", 0 ], response.parsed_body["data"].values_at("source", "text", "total")
    assert_equal I18n.t("originals.text.scanned", code: scan.code), response.parsed_body.dig("data", "note")

    as_token("agente") { post_json document_artifact_path(scan), { kind: "documento", title: "Cardápio de Natal", text: "Panetone de fermentação natural.", prov: "doc" } }
    assert_response :created
    assert_equal "Panetone de fermentação natural.", scan.reload.extracted_text
  end

  test "answers a PDF the reader cannot open with its text unavailable here, and never an error" do
    broken = capture_pdf("orcamento-quebrado.pdf", "%PDF-1.4\n#{"x" * 200}")

    assert_equal [ nil, "", 0, note_of(:pdf_unreadable, broken) ], text_of(broken)
    assert_match "indisponível aqui", note_of(:pdf_unreadable, broken)
  end

  # The 688 bytes of #68, over the JSON face, with the limits as they are.
  test "answers why a PDF that broke the reader was not read, and does not read it again after a restart" do
    with_a_cache_that_outlives_a_restart do
      hostile = capture_pdf("orcamento-de-688-bytes.pdf", BakeryPdf.far_apart)
      assert_equal [ nil, "", 0, note_of(:pdf_memory, hostile) ], text_of(hostile)

      Original::Text::PDF_TEXTS.clear
      with_a_reader("raise 'read again'") do
        assert_equal note_of(:pdf_memory, hostile), text_of(hostile).last
        as_token("leitura") { get_json documents_inbox_path }
        listed = response.parsed_body.dig("data", "originals").find { it["code"] == hostile.code }
        assert_equal [ nil, note_of(:pdf_memory, hostile) ], listed.values_at("text", "note"), "the list says it too"
      end
    end
  end

  test "keeps nothing against a PDF that was not read this time, and lets no text take its place meanwhile" do
    with_a_cache_that_outlives_a_restart do
      pdf = capture_pdf("orcamento-da-reforma.pdf", BakeryPdf.bytes(BakeryPdf::BUDGET))
      begin
        Original::PdfText::TURN.push(true)
        assert_equal note_of(:pdf_busy, pdf), text_of(pdf).last
        as_token("agente") { post_json document_artifact_path(pdf), { kind: "documento", title: "Orçamento", text: "Outras palavras.", prov: "doc" } }
        assert_response :unprocessable_entity
        assert_equal note_of(:pdf_busy, pdf), response.parsed_body.dig("error", "message")
        assert_nil pdf.reload.artifact
      ensure
        Original::PdfText::TURN.clear
      end
      assert_equal "pdf", text_of(pdf).first
    end
  end

  test "refuses the agent's text for a PDF that has its own" do
    pdf = capture_pdf("orcamento-da-reforma.pdf", BakeryPdf.bytes(BakeryPdf::BUDGET))

    assert_no_changes -> { [ Artifact.count, Event.count ] } do
      as_token("agente") { post_json document_artifact_path(pdf), { kind: "documento", title: "Orçamento", text: "Outro texto.", prov: "doc" } }
    end
    assert_equal [ "validation", "text" ], response.parsed_body["error"].values_at("code", "field")
  end

  test "reads a plain-text file past one chunk in slices whose join is the file read at once, characters cut by the chunk included" do
    chunk = Original::Text::CHUNK_BYTES

    [ 1, 2, 3 ].each do |cut|
      # An emoji whose bytes the chunk cuts after `cut` of them, then a broken character, then the rest.
      bytes = ("a" * (chunk - cut)).b + "🍞".b + "\xE2\x82".b + " fim da fornada   ok".b
      original = acting_as(:owner) { Original.capture(io: StringIO.new(bytes), filename: "fornada-#{cut}.txt") }
      expected = bytes.dup.force_encoding(Encoding::UTF_8).scrub("\u{FFFD}")

      text = Original::Text.new(original)
      assert_equal [ "🍞\u{FFFD} fim", expected.length ], text.slice(offset: chunk - cut, limit: 6).then { [ it.text, it.total ] }, "cut after #{cut}"

      read, offset = +"", 0
      while offset
        slice = text.slice(offset:, limit: Original::Text::MAX_LIMIT)
        read << slice.text
        offset = slice.next_offset
      end
      assert_equal expected, read, "cut after #{cut}"
    end
  end

  test "counts as space in SQL exactly the characters blank? does" do
    spaces = (0..0xFFFF).reject { (0xD800..0xDFFF).cover?(it) }.select { [ it ].pack("U").blank? }

    assert_equal spaces, Original::Text::BLANKS
  end

  test "agrees with the list on a text of spaces alone: neither takes it for extracted text" do
    originals(:slack_forno).update_columns(extracted_text: "   　\n\t")

    as_token("leitura") { get_json documents_inbox_path }
    assert_equal "file", response.parsed_body["data"]["originals"].find { it["code"] == "SRC-0904" }["text"]

    as_token("leitura") { get_json document_text_path("SRC-0904") }
    assert_equal [ "file", file_fixture("slack-forno-e-farinha.md").read ], response.parsed_body["data"].values_at("source", "text")
  end

  test "reads an empty slice at the largest offset, and refuses one past it" do
    as_token("agente") { get_json document_text_path("SRC-0904"), offset: Original::Text::MAX_OFFSET }
    assert_response :success
    assert_equal [ "", Original::Text::MAX_OFFSET, nil ], response.parsed_body["data"].values_at("text", "offset", "next_offset")

    [ Original::Text::MAX_OFFSET + 1, 10**30 ].each do |offset|
      as_token("agente") { get_json document_text_path("SRC-0904"), offset: }
      assert_response :bad_request, offset.to_s
      assert_equal [ "usage", "offset" ], response.parsed_body["error"].values_at("code", "field"), offset.to_s
    end
  end

  test "refuses a negative offset, a limit past the slice's cap, and an original Brain does not have" do
    [ { offset: -1 }, { limit: 0 }, { limit: Original::Text::MAX_LIMIT + 1 } ].each do |params|
      as_token("agente") { get_json document_text_path("SRC-0904"), **params }
      assert_response :bad_request, params.inspect
      assert_equal "usage", response.parsed_body.dig("error", "code")
    end

    as_token("agente") { get_json document_text_path("SRC-9999") }
    assert_response :not_found
  end

  # -- inbox.snapshot_save ------------------------------------------------------------------------------------------------

  test "saves a new pull under its key as an agent's fact, and a pull equal to the key's last one as silence" do
    content = "_pull: 2026-12-18T07:00\nmarina-demo: a fornada de teste ficou para sexta"

    as_token("agente") { post_json documents_snapshots_path, { source_key: "slack-confeitaria", prefix: "slack", content: } }
    assert_response :created
    original = Original.order(:id).last
    assert_equal [ "saved", true, "slack", "slack-confeitaria" ], response.parsed_body["data"].values_at("outcome", "changed", "kind", "key")
    assert_equal [ "original_captured", "agent", "doc", "slack-confeitaria" ], original.events.sole.then { [ it.action, it.presence, it.prov, it.source ] }
    assert_equal "#{content}\n", original.file.download.force_encoding(Encoding::UTF_8)

    assert_no_changes -> { [ Original.count, Event.count ] } do
      as_token("auto-sync") { post_json documents_snapshots_path, { source_key: "slack-confeitaria", content: "_pull: 2026-12-18T09:00\n\n#{content.lines.last}\n\n" } }
    end
    assert_response :success
    assert_equal [ "unchanged", false, original.code ], response.parsed_body["data"].values_at("outcome", "changed", "code")
    assert_match "sem novidades", response.parsed_body["summary"]
  end

  test "finds the original that has the same bytes under another key, and keeps a changed pull as a new original" do
    content = file_fixture("manual-do-forno.md").read

    assert_no_difference -> { Original.count } do
      as_token("agente") { post_json documents_snapshots_path, { source_key: "drive-manual", content: } }
    end
    assert_equal [ "known", "SRC-0905" ], response.parsed_body["data"].values_at("outcome", "code")

    as_token("auto-sync") { post_json documents_snapshots_path, { source_key: "slack-forno-e-farinha", content: "heitor-demo: a massa madre precisa de mais um dia", captured_at: "2026-12-18T07:00:00-03:00" } }
    assert_response :created
    original = Original.order(:id).last
    assert_equal [ "slack-forno-e-farinha", "slack", Time.utc(2026, 12, 18, 10) ], [ original.key, original.kind, original.captured_at ]
    assert_equal "unattended", original.events.sole.presence
  end

  test "keeps unicode and the separators of a pull as they came" do
    content = "sonia-demo: nota fiscal   conferida   ok \u0085 fim 🍞"

    as_token("agente") { post_json documents_snapshots_path, { source_key: "slack-contas", content: } }
    original = Original.order(:id).last
    assert_equal "#{content}\n", original.file.download.force_encoding(Encoding::UTF_8)

    as_token("agente") { get_json document_text_path(original) }
    assert_equal "#{content}\n", response.parsed_body.dig("data", "text")
  end

  test "refuses an empty pull, a key past its cap, an extension that is not letters and digits or is a file that runs, and a capture time it cannot read" do
    [
      [ { source_key: "slack-vazio", content: "  \n " }, :unprocessable_content, "validation", "content" ],
      [ { source_key: "s" * 201, content: "x" }, :bad_request, "usage", "source_key" ],
      [ { source_key: "slack-x", content: "x", ext: "../md" }, :unprocessable_content, "validation", "ext" ],
      [ { source_key: "slack-x", content: "x", ext: "bat" }, :unprocessable_content, "validation", "ext" ],
      [ { source_key: "slack-x", content: "x", ext: "Terminal" }, :unprocessable_content, "validation", "ext" ],
      [ { source_key: "slack-x", content: "x", ext: "md.command" }, :unprocessable_content, "validation", "ext" ],
      [ { source_key: "slack-x", content: "x", captured_at: "ontem" }, :bad_request, "usage", "captured_at" ],
      [ { key: "slack-x", content: "x" }, :bad_request, "usage", "key" ]
    ].each do |body, status, code, field|
      assert_no_changes -> { [ Original.count, Event.count ] } do
        as_token("agente") { post_json documents_snapshots_path, body }
      end
      assert_response status, body.inspect
      assert_equal [ code, field ], response.parsed_body["error"].values_at("code", "field"), body.inspect
    end
  end

  # apps/brain #86: an unattended run whose save failed was told, on the next one, that Brain already had it.
  test "tells an unattended run that a full disk kept nothing, stores the pull it sends again, and stores it once more when its file is lost" do
    body = { source_key: "slack-confeitaria", prefix: "slack", content: "marina-demo: acabou o fermento" }
    just_before(IO, :copy_stream) { |*| raise Errno::ENOSPC }

    assert_no_difference [ -> { Original.count }, -> { Event.count } ] do
      as_token("auto-sync") { post_json documents_snapshots_path, body }
    end
    assert_response :unprocessable_entity
    assert_match "o disco recusou a gravação e nada foi guardado", response.parsed_body["error"]["message"]

    as_token("auto-sync") { post_json documents_snapshots_path, body }
    assert_response :created
    original = Original.find_by!(code: response.parsed_body["data"]["code"])
    assert original.file_whole?

    File.delete(ActiveStorage::Blob.service.path_for(original.file.key))
    as_token("auto-sync") { post_json documents_snapshots_path, body }
    assert_response :ok
    assert_equal [ original.code, true ], [ response.parsed_body["data"]["code"], original.file_whole? ]
  end

  test "refuses a snapshot to a token that only reads" do
    assert_no_difference -> { Original.count } do
      as_token("leitura") { post_json documents_snapshots_path, { source_key: "slack-x", content: "x" } }
    end
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
  end

  # -- inbox.artifact_write -----------------------------------------------------------------------------------------------

  test "writes the artifact with its people and plan nodes, sourced to its original" do
    as_token("agente") do
      post_json document_artifact_path("SRC-0904"), { kind: "conector", title: "Slack: a massa madre", summary: "**Pronta** amanhã.",
        people: [ "heitor-demo" ], projects: [ "PROJ-92" ], deliverable: "PROJ-92.1", prov: "doc" }
    end

    assert_response :created
    artifact = originals(:slack_forno).reload.artifact
    assert_equal [ "conector", [ "heitor-demo" ], [ "PROJ-92" ], "PROJ-92.1", "SRC-0904" ],
      [ artifact.kind, artifact.people.map(&:slug), artifact.project_codes, artifact.deliverable_code, artifact.source ]
    assert_equal [ "artifact_written", "agent" ], Event.order(:id).last.then { [ it.action, it.presence ] }
    assert_equal "inbox", response.parsed_body.dig("data", "status"), "marking it processed is its own step"
  end

  test "writes the artifact and the agent's transcription together, or neither when a part is refused" do
    video = acting_as(:owner) { Original.capture(io: StringIO.new("áudio"), filename: "reuniao-da-escala.m4a") }
    call = { kind: "reunião", title: "Reunião da escala", text: ONE_LINE, people: [ "heitor-demo" ], projects: [ "PROJ-92" ], prov: "doc" }

    [
      [ { people: [ "heitor-demo", "ninguem-demo" ] }, "not_found", nil ],
      [ { deliverable: "PROJ-99.1" }, "validation", "deliverable" ],
      [ { prov: nil }, "validation", "prov" ]
    ].each do |change, code, field|
      assert_no_changes -> { [ Artifact.count, Event.count, ArtifactPerson.count ] } do
        as_token("agente") { post_json document_artifact_path(video), call.merge(change).compact }
      end
      assert_equal [ code, field ], response.parsed_body["error"].values_at("code", "field"), change.inspect
      assert_nil video.reload.extracted_text, "#{change.inspect}: the text went back with the artifact"
    end

    as_token("agente") { post_json document_artifact_path(video), call }
    assert_response :created
    assert_equal [ "reuniao", ONE_LINE ], [ video.reload.artifact.kind, video.extracted_text ]
    assert_equal %w[ original_transcribed artifact_written ], Event.order(:id).last(2).map(&:action)
    assert_equal ONE_LINE.length, response.parsed_body.dig("data", "text_characters")
  end

  test "refuses a second artifact, and a transcription that would replace another, leaving the first whole" do
    video = transcribed_video("Primeira transcrição.")

    assert_no_difference -> { Event.count } do
      as_token("agente") { post_json document_artifact_path(video), { kind: "reuniao", title: "De novo", prov: "doc" } }
    end
    assert_response :unprocessable_content
    assert_match "já", response.parsed_body.dig("error", "message")

    other = acting_as(:owner) { Original.capture(io: StringIO.new("outro áudio"), filename: "conversa.m4a") }
    acting_as(:agent) { other.transcribe("O que foi dito.", prov: "doc") }
    as_token("agente") { post_json document_artifact_path(other), { kind: "reuniao", title: "Conversa", text: "Outra coisa.", prov: "doc" } }
    assert_equal [ "validation", "text" ], response.parsed_body["error"].values_at("code", "field")
    assert_equal [ "O que foi dito.", nil ], [ other.reload.extracted_text, other.artifact ]
  end

  test "refuses a transcription for an original whose file Brain reads itself, leaving no artifact and no text" do
    assert_no_changes -> { [ Artifact.count, Event.count ] } do
      as_token("agente") { post_json document_artifact_path("SRC-0904"), { kind: "conector", title: "Slack", text: "Outro texto.", prov: "doc" } }
    end

    assert_response :unprocessable_content
    assert_equal [ "validation", "text" ], response.parsed_body["error"].values_at("code", "field")
    assert_equal I18n.t("originals.refusals.text_readable", action: "original_transcribed", code: "SRC-0904"), response.parsed_body.dig("error", "message")
    assert_equal [ nil, nil ], originals(:slack_forno).reload.then { [ it.extracted_text, it.artifact ] }
  end

  test "refuses an artifact for an original that left the inbox, processed or discarded" do
    acting_as(:owner) { originals(:manual_forno).discard(reason: "manual repetido") }

    %w[ SRC-0901 SRC-0905 ].each do |code|
      assert_no_changes -> { [ Artifact.count, Event.count ] } do
        as_token("agente") { post_json document_artifact_path(code), { kind: "documento", title: "De novo", prov: "doc" } }
      end
      assert_response :unprocessable_content, code
      assert_equal I18n.t("artifacts.refusals.original_not_in_inbox", action: "artifact_written", original: code), response.parsed_body.dig("error", "message")
    end
  end

  test "lets Auto-sync and an agent relaying the owner write an artifact, and refuses a token that only reads" do
    as_token("leitura") { post_json document_artifact_path("SRC-0904"), { kind: "conector", title: "Slack", prov: "doc" } }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    as_token("auto-sync") { post_json document_artifact_path("SRC-0904"), { kind: "conector", title: "Slack", prov: "doc" } }
    assert_response :created
    assert_equal "unattended", Event.order(:id).last.presence

    as_token("agente-relay") { post_json document_artifact_path("SRC-0905"), { kind: "documento", title: "Manual do forno", quote: "pode registrar o manual" } }
    assert_response :created
    assert_equal [ "agent", "pode registrar o manual", "declarado" ], Event.order(:id).last.then { [ it.presence, it.quote, it.prov ] }
  end

  test "undoes an artifact written with a transcription, the text included, and back again" do
    video = acting_as(:owner) { Original.capture(io: StringIO.new("áudio"), filename: "reuniao-da-vitrine.m4a") }
    acting_as(:agent) { video.write_artifact(kind: "reuniao", title: "Vitrine", text: "A vitrine chega dia 20.", prov: "doc") }
    transcribed, written = video.events.where(action: "original_transcribed").sole, Artifact.find_by!(original: video).events.sole

    acting_as(:owner) { written.undo(reason: "artefato errado") }
    acting_as(:owner) { transcribed.undo(reason: "transcrição errada") }
    assert_equal [ nil, nil ], [ video.reload.artifact, video.extracted_text ]

    acting_as(:owner) { video.events.where(action: "original_transcription_forgotten").sole.undo(reason: "era a certa") }
    assert_equal "A vitrine chega dia 20.", video.reload.extracted_text
  end

  # -- inbox.archive and inbox.discard ------------------------------------------------------------------------------------

  test "marks an original processed only after its artifact, and returns it to the inbox on undo" do
    as_token("agente") { post_json document_processing_path("SRC-0904"), { prov: "doc" } }
    assert_response :unprocessable_content
    assert_equal "inbox", originals(:slack_forno).reload.status

    acting_as(:agent) { originals(:slack_forno).write_artifact(kind: "conector", title: "Slack da padaria", prov: "doc") }
    as_token("auto-sync") { post_json document_processing_path("SRC-0904"), { prov: "doc" } }
    assert_response :success
    assert_equal [ "processed", "processed" ], [ response.parsed_body.dig("data", "status"), originals(:slack_forno).reload.status ]

    as_token("agente") { get_json documents_inbox_path }
    assert_not_includes response.parsed_body.dig("data", "originals").pluck("code"), "SRC-0904"

    acting_as(:owner) { originals(:slack_forno).events.where(action: "original_processed").sole.undo(reason: "faltou um fato") }
    assert_equal "inbox", originals(:slack_forno).reload.status
  end

  test "discards an original with its reason, refuses one without, and one that already left the inbox" do
    as_token("agente") { post_json document_discard_path("SRC-0905"), { prov: "doc" } }
    assert_equal [ "gate_required", "reason" ], response.parsed_body["error"].values_at("code", "field"),
      "the blank reason is the gate's refusal now, asked of every voice"

    as_token("agente") { post_json document_discard_path("SRC-0905"), { reason: "manual repetido", prov: "doc" } }
    assert_response :success
    assert_equal [ "descartado", "manual repetido" ], originals(:manual_forno).reload.then { [ it.status, it.discard_reason ] }

    as_token("agente") { post_json document_discard_path("SRC-0905"), { reason: "de novo", prov: "doc" } }
    assert_response :unprocessable_content
    as_token("agente") { post_json document_discard_path("SRC-0901"), { reason: "já processado", prov: "doc" } }
    assert_response :unprocessable_content
  end

  test "lets the owner discard from his session, behind his gate, speaking for himself" do
    sign_in
    post "#{document_discard_path("SRC-0905")}.json", params: { reason: "não é nosso forno" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :forbidden
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "his face answers the gate without its answer"

    post document_discard_path("SRC-0905"), headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }
    ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    post document_discard_path("SRC-0905"), params: { reason: "não é nosso forno", gate: { ticket: } },
      headers: { "Accept" => "text/vnd.turbo-stream.html, text/html" }

    assert_response :redirect
    assert_equal [ "owner", "declarado" ], Event.order(:id).last.then { [ it.presence, it.prov ] }
    assert_equal "descartado", originals(:manual_forno).reload.status
  end

  private
    def text_of(original)
      as_token("agente") { get_json document_text_path(original) }
      assert_response :success
      response.parsed_body["data"].values_at("source", "text", "total", "note")
    end

    def note_of(reason, original) = I18n.t(reason, scope: "originals.text", code: original.code, **Original::Text::LIMITS.call)

    def capture_pdf(name, bytes)
      acting_as(:owner) { Original.capture(io: StringIO.new(bytes.b), filename: name) }
    end

    def transcribed_video(text)
      video = acting_as(:owner) { Original.capture(io: StringIO.new("áudio #{text.hash}"), filename: "reuniao-gravada.m4a") }
      acting_as(:agent) { video.write_artifact(kind: "reuniao", title: "Reunião gravada", text:, prov: "doc") }
      video.reload
    end

    def sign_in
      get dev_session_path
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        @token = name
        yield
      end
    end

    def get_json(path, **query)
      get "#{path}.json", params: query, headers: { "Authorization" => "Bearer #{@token}" }
    end

    def post_json(path, body)
      post "#{path}.json", params: body.to_json, headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end
end
