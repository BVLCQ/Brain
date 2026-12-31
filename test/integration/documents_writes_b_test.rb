require "test_helper"

# The writes of P3-12b on both faces and every presence: the quick note (`inbox.note`, `n`), the discard with a reason
# behind its gate (`inbox.discard`, `x`), Marcar como visto one (`inbox.seen`, `s`) or all (`inbox.seen_all`, `t`) with
# the "Novos, ainda não vistos" block, and the origin beside each inbox row. A Turbo form submit from a page of Brain's,
# as the owner's browser sends one; the tokens speak for the other presences.
class DocumentsWritesBTest < ActionDispatch::IntegrationTest
  include DropFixtures

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze

  READER = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/documentos/SRC-0905" }.freeze

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
  end

  # -- the quick note (`n`) --------------------------------------------------------------------------------------------

  test "writes a quick note from the form, and it waits in the inbox and in the news" do
    sign_in
    get new_documents_note_path
    assert_response :success
    assert_select "form[action=?][method=post]", documents_notes_path
    assert_select "form[action=?] textarea[name=?]", documents_notes_path, "document[text]"

    assert_difference -> { Original.count }, 1 do
      post documents_notes_path, params: { document: { text: "Forno a lenha custa 18% menos na instalação" } }
    end
    assert_redirected_to documents_path

    note = Original.order(:id).last
    assert_equal [ "notes", "inbox", "enviado" ], [ note.kind, note.status, note.origin ]
    follow_redirect!
    assert_select "#toasts", text: /#{note.code} na caixa de entrada/
    assert_select "[data-document=?]", note.code
    assert_select "[data-unseen] li", text: /#{note.code}/
    assert_select "main", text: / · 6 novos/ # the purpose line counts the news
  end

  test "puts the form back with the refusal when the note is blank, and answers the JSON face in F-06" do
    sign_in
    assert_no_difference -> { Original.count } do
      post documents_notes_path, params: { document: { text: "  " } }
    end
    assert_response :unprocessable_content
    assert_select "dialog[data-form-dialog] [data-field-error]", text: /a nota está vazia/

    as_token("agente") do
      post_json documents_notes_path, text: ""
      assert_response :unprocessable_content
      assert_match(/original_captured: a nota está vazia/, response.parsed_body.dig("error", "message"))
    end
  end

  test "the same note twice is one original, and the answer says so" do
    sign_in
    post documents_notes_path, params: { document: { text: "Pesar a farinha antes de amassar" } }
    first = Original.order(:id).last

    assert_no_difference [ -> { Original.count }, -> { Event.count } ] do
      post documents_notes_path, params: { document: { text: "Pesar a farinha antes de amassar" } }
    end
    follow_redirect!
    assert_select "#toasts", text: /já está no Brain como #{first.code}/
  end

  test "answers the note on the JSON face for every presence that may record it" do
    as_token("agente") do
      assert_difference -> { Original.count }, 1 do
        post_json documents_notes_path, text: "O agente anotou o pedido", prov: "declarado", source: "chat com o dono"
      end
      assert_response :success
      note = Original.order(:id).last
      assert_equal [ "notes", "inbox", "agent" ], [ note.kind, note.status, note.events.sole.presence ]
      assert_equal note.code, response.parsed_body.dig("data", "code")
    end

    as_token("auto-sync") do
      assert_difference -> { Original.count }, 1 do
        post_json documents_notes_path, text: "Rotina da noite", prov: "sistema"
      end
      assert_response :success
    end

    as_token("agente-relay") do
      post_json documents_notes_path, text: "Nota do relay", quote: "anota isso", prov: "declarado"
      assert_response :success
      relayed = Original.order(:id).last.events.sole
      assert_equal [ "agent", "anota isso" ], [ relayed.presence, relayed.quote ]
    end

    as_token("leitura") do
      post_json documents_notes_path, text: "sem escrita"
      assert_response :forbidden
    end
  end

  # -- Marcar como visto, one and all -----------------------------------------------------------------------------------

  test "marks one seen from the reader, and the block loses the row" do
    sign_in
    get document_path("SRC-0905")
    assert_select "form[action=?]", document_seen_path("SRC-0905")
    get documents_path
    assert_select "[data-unseen] li", text: /SRC-0905/

    post document_seen_path("SRC-0905")
    assert_redirected_to document_path("SRC-0905")

    event = originals(:manual_forno).events.where(action: "original_seen").sole
    assert_equal [ "owner", "declarado", "painel" ], [ event.presence, event.prov, event.source ]

    follow_redirect!
    assert_select "#toasts", text: /SRC-0905 marcado como visto/
    assert_select "form[action=?]", document_seen_path("SRC-0905"), count: 0
    get documents_path
    assert_select "[data-unseen] li", text: /SRC-0905/, count: 0
  end

  test "marks all the news at once, one event each, and the block goes empty" do
    sign_in
    get documents_path
    assert_select "form[action=?][method=post]", documents_seen_all_path
    before = Original.unseen.count
    assert_operator before, :>=, 1

    assert_difference -> { Event.where(action: "original_seen").count }, before do
      post documents_seen_all_path
    end
    assert_redirected_to documents_path
    assert_empty Original.unseen

    follow_redirect!
    assert_select "#toasts", text: /marcados como vistos/
    assert_select "[data-unseen]", count: 0
    assert_select "form[action=?]", documents_seen_all_path, count: 0
  end

  test "answers the marks on the JSON face, with the provenance an agent states" do
    as_token("agente") do
      post_json document_seen_path("SRC-0905"), prov: "sistema"
      assert_response :success
      event = originals(:manual_forno).events.where(action: "original_seen").sole
      assert_equal [ "agent", "sistema" ], [ event.presence, event.prov ]
    end

    as_token("auto-sync") do
      post_json documents_seen_all_path, prov: "sistema"
      assert_response :success
      assert_empty Original.unseen
    end
  end

  # -- the discard with a reason, behind its gate ------------------------------------------------------------------------

  test "opens the reason gate's dialog from the reader, and discards once he answers it" do
    sign_in
    get document_path("SRC-0905")
    assert_select "form[action=?]", document_discard_path("SRC-0905")

    post document_discard_path("SRC-0905"), headers: READER
    assert_response :unprocessable_content
    assert_select "dialog[data-gate=reason]"
    assert_select "[data-gate-preview]", text: /SRC-0905/
    assert_no_changes -> { originals(:manual_forno).reload.status } do
      original_status
    end

    answer_with_reason "manual repetido: o mesmo do forno antigo"

    assert_redirected_to document_path("SRC-0905")
    assert_equal [ "descartado", "manual repetido: o mesmo do forno antigo" ],
      originals(:manual_forno).reload.then { [ it.status, it.discard_reason ] }
    follow_redirect!
    assert_select "#toasts", text: /descartado/
    assert_select "[data-command=undo]", text: /Desfazer/ # the toast offers Devolver à caixa de entrada
    get document_path("SRC-0905")
    assert_select "main", text: /descartado: manual repetido/ # the reader's line, the reason beside the title
    assert_select "form[action=?]", document_discard_path("SRC-0905"), count: 0 # no control once it left the inbox
  end

  test "refuses the blank reason again in the dialog, and on the JSON face, writing nothing" do
    sign_in
    post document_discard_path("SRC-0905"), headers: READER
    ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    [ "", "  ", " \u0085 ", " \u2028\u2029 " ].each do |blank|
      status = originals(:manual_forno).status
      post document_discard_path("SRC-0905"), params: { reason: blank, gate: { ticket: } }, headers: READER
      assert_response :unprocessable_content, blank.inspect
      assert_select "[data-gate-error=reason]"
      assert_equal status, originals(:manual_forno).reload.status, blank.inspect
    end

    as_token("agente") do
      post_json document_discard_path("SRC-0905"), reason: "  ", prov: "doc"
      assert_response :forbidden
      assert_equal "gate_required", response.parsed_body.dig("error", "code")
      assert_equal "reason", response.parsed_body.dig("error", "field")
    end
    assert_equal "inbox", originals(:manual_forno).reload.status
  end

  test "an agent relaying the owner's discard answers the gate with the quote and the reason" do
    as_token("agente-relay") do
      assert_difference -> { Event.count }, 2 do # the discard, and the approval it records via cli
        post_json document_discard_path("SRC-0905"), reason: "o dono disse que é ruído", quote: "ok", prov: "declarado"
      end
      assert_response :success
      event = originals(:manual_forno).events.where(action: "original_discarded").sole
      assert_equal [ "agent", "declarado", "ok" ], [ event.presence, event.prov, event.quote ]
    end
    assert_equal "cli", Approval.last.via
  end

  test "an agent alone and an unattended run discard with a reason, and no approval is taken" do
    assert_no_difference -> { Approval.count } do
      as_token("agente") do
        post_json document_discard_path("SRC-0905"), reason: "leitura vazia", prov: "doc"
        assert_response :success
      end
    end
    assert_equal "descartado", originals(:manual_forno).status
  end

  test "an agent alone is refused the undo of the discard that was the owner's (#70), in his words" do
    sign_in
    post document_discard_path("SRC-0905"), headers: READER
    answer_with_reason "repetido"
    event = originals(:manual_forno).events.where(action: "original_discarded").sole

    as_token("agente") do
      post_json event_undo_path(event), {}
      assert_response :forbidden
      assert_match(/o que o dono fez/, response.parsed_body.dig("error", "message"))
    end
    assert_equal "descartado", originals(:manual_forno).reload.status
  end

  # -- the origin beside each inbox row -----------------------------------------------------------------------------------

  test "shows how each original came in, beside its inbox row and on the reader's line" do
    acting_as(:owner) do
      Original.snapshot(key: "slack-caixa", content: "sonia-demo: trouxe o orçamento.\n", prov: "doc", source: "slack-caixa")
    end

    sign_in
    get documents_path

    assert_select "[data-document=SRC-0904]", text: /instantâneo, pelo agente/
    assert_select "[data-document=SRC-0905]", text: /enviado por você/
    assert_equal Original.inbox.where(origin: "enviado").count,
      css_select("[data-document]").count { |row| row.text.include?("enviado por você") && !row.text.include?("(copiado)") && !row.text.include?("(movido)") }

    get document_path("SRC-0904")
    assert_select "main", text: /instantâneo, pelo agente/
  end

  test "says whose send it was: an agent's note and an agent's capture are his own words, the relay's is his" do
    sign_in
    post documents_notes_path, params: { document: { text: "Nota do dono na mesa" } }
    as_token("agente") { post_json documents_notes_path, text: "Nota do agente", prov: "declarado", source: "chat com o dono" }
    as_token("agente-relay") { post_json documents_notes_path, text: "Nota do relay", quote: "anota isso", prov: "declarado" }
    as_token("auto-sync") { post_json documents_notes_path, text: "Nota da rotina", prov: "sistema" }

    notes = Original.where(kind: "notes").order(:id)
    owner_note, agent_note, relay_note, routine_note = notes.to_a

    get documents_path
    assert_select "[data-document=?]", owner_note.code, text: /enviado por você/
    assert_select "[data-document=?]", agent_note.code, text: /enviado pelo agente/
    assert_select "[data-document=?]", routine_note.code, text: /enviado pelo agente/
    get document_path(agent_note.code)
    assert_select "main", text: /enviado pelo agente/
    get document_path(relay_note.code)
    # the relay spoke with his words, so the send is his
    assert_select "main", text: /enviado por você/
  end

  test "an agent's copy is said as his when it lands, and refused where his word is missing" do
    file = drop_folder.join("orcamento-da-mesa.txt")
    file.write("Orçamento da mesa")
    Brain::BearerAuth.with_tokens(TOKENS) do
      as_token("agente-relay") do
        assert_difference -> { Original.count }, 1 do
          post_json documents_captures_path, paths: [ file.to_s ], quote: "traz o orçamento", prov: "declarado"
        end
        assert_response :success
      end

      as_token("agente") do
        post_json documents_captures_path, paths: [ file.to_s ], prov: "observado"
        assert_response :forbidden
      end
      as_token("auto-sync") do
        post_json documents_captures_path, paths: [ file.to_s ], prov: "sistema"
        assert_response :forbidden
      end
    end

    sign_in
    get documents_path
    assert_select "[data-document=?]", Original.where(origin: "copiado").order(:id).last.code, text: /enviado por você \(copiado\)/
    assert_equal 1, Original.where(origin: "copiado").count, "nothing landed without his word"
  end

  # -- the together-undo's receipt ----------------------------------------------------------------------------------------

  test "the receipt offers the together-undo while one undo carries it, and says the truth above that" do
    sign_in
    46.times { |n| acting_as(:owner) { Original.capture(io: StringIO.new("conteúdo #{n}"), filename: "novo-#{n}.md") } }
    post documents_seen_all_path
    follow_redirect!
    assert_select "#toasts", text: /51 novos marcados como vistos\./
    assert_select "#toasts [data-command=undo]" # one undo takes 51 together, and the button is offered

    149.times { |n| acting_as(:owner) { Original.capture(io: StringIO.new("conteúdo da mesa #{n}"), filename: "mesa-#{n}.md") } }
    post documents_seen_all_path
    follow_redirect!
    assert_select "#toasts", text: /149 novos marcados como vistos\. São muitos para um Desfazer só/
    assert_select "#toasts [data-command=undo]", count: 0 # no button for a together-undo that cannot be carried
  end

  test "the discard's Desfazer says what came back, without the approval's noise" do
    sign_in
    post document_discard_path("SRC-0905"), headers: READER
    answer_with_reason "repetido"
    discard_event = originals(:manual_forno).events.where(action: "original_discarded").sole

    post event_undo_path(discard_event) # the toast's form: the one event, no together
    assert_response :see_other
    follow_redirect!
    assert_select "#toasts", text: /Desfeito: descartou SRC-0905\./ # what came back, named
    refute css_select("#toasts").first.text.include?("aprovou"), "the approval's noise is not the toast's news"
    assert_equal "inbox", originals(:manual_forno).reload.status
  end

  private
    def answer_with_reason(reason)
      post document_discard_path("SRC-0905"),
        params: { reason:, gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }, headers: READER
    end

    def original_status
      originals(:manual_forno).status
    end

    def sign_in
      get dev_session_path
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        @token = name
        yield
      end
    end

    def post_json(path, body)
      post "#{path}.json", params: body.to_json, headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end
end
