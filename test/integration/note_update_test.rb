require "test_helper"

# Editar a nota (`inbox.note_update`, P3-16c) on both faces: the note's own form on the note's page, the refusals that keep what he typed,
# two tabs, and what an agent, a relay and the routine may do.
class NoteUpdateTest < ActionDispatch::IntegrationTest
  include QuickNotes, TaskTestHelper

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    get dev_session_path
    @note = quick_note("Forno a lenha custa 18% menos\nver com o Caio-demo")
  end

  test "opens the note's own form over its page, saves it, and Desfazer gives the text back" do
    get document_path(@note)
    assert_select "a[data-command=inbox-note-update][href=?]", edit_document_note_path(@note), text: /Editar/

    get edit_document_note_path(@note)
    assert_select "[data-reader] pre", text: /custa 18% menos/
    assert_select "dialog[data-form-dialog] h2", text: "Editar a nota #{@note.code}"
    assert_select "form[action=?] textarea[name='document[text]']", document_note_path(@note) do |areas|
      assert_equal "Forno a lenha custa 18% menos\nver com o Caio-demo", areas.sole.text.delete_prefix("\n")
    end

    save "Forno misto custa 9% menos", version: shown_version
    assert_redirected_to document_path(@note.code)
    follow_redirect!
    assert_select "#toasts", text: /#{@note.code} · nota editada\./
    assert_select "[data-reader] pre", text: /Forno misto custa 9% menos/

    post event_undo_path(@note.events.order(:id).last), headers: { "Referer" => document_url(@note) }
    follow_redirect!
    assert_select "#toasts", text: /Desfeito: editou a nota #{@note.code}/
    assert_select "[data-reader] pre", text: /custa 18% menos/
  end

  test "says so when nothing changed, and records nothing" do
    assert_no_difference("Event.count") { save "Forno a lenha custa 18% menos\r\nver com o Caio-demo" }
    follow_redirect!
    assert_select "#toasts", text: /nada mudou na nota/
    assert_select "#toasts button", text: /Desfazer/, count: 0
  end

  test "keeps what he typed when another tab saved first, and refuses it again" do
    get edit_document_note_path(@note)
    opened = shown_version
    save "O que a outra aba gravou", version: opened

    2.times do
      assert_no_difference("Event.count") { save "O que esta aba escreveu", version: opened }
      assert_response :unprocessable_entity
      assert_select "[data-form-error]", text: /mudou depois que você abriu esta edição.*Ver como está agora/m
      assert_select "textarea", text: "O que esta aba escreveu"
      assert_equal opened, shown_version
    end
    assert_equal "O que a outra aba gravou\n", @note.reload.note_text
  end

  test "keeps what he typed when the agent read the note, or it left the inbox, while the form was open" do
    acting_as(:agent) { Artifact.write(original: @note, kind: "documento", title: "O forno", prov: "observado", source: @note.code) }
    save "Tarde demais"
    assert_response :unprocessable_entity
    assert_select "[data-form-error]", text: /já há registro no Brain que se apoia no texto de #{@note.code}/
    assert_select "textarea", text: "Tarde demais"

    other = quick_note("Comprar lenha")
    acting_as(:owner) { other.discard(reason: "já comprada") }
    patch document_note_path(other), params: { document: { text: "Tarde demais" } }
    assert_select "[data-form-error]", text: /já saiu da caixa de entrada/

    [ @note, other, originals(:manual_forno) ].each do |locked|
      get document_path(locked)
      assert_select "[data-command=inbox-note-update]", count: 0
      get edit_document_note_path(locked)
      assert_redirected_to document_path(locked.code)
      assert_match(/\A#{locked.code}|\Ajá há registro no Brain/, flash[:alert])
    end
  end

  test "puts a refusal of the text beside its field" do
    save " \u2028 "
    assert_select "[data-field=text] [data-field-error]", text: /a nota está vazia/

    save "a" * 10_001
    assert_response :unprocessable_entity
    assert_select "form[action=?]", document_note_path(@note), { count: 1 }, "his long text comes back in the note's form, never in a new note's"
    assert_select "[data-field=text] [data-field-error]", text: /passa de 10000 caracteres/
    assert_equal 10_001, css_select("textarea").sole.text.strip.length
  end

  test "answers an address of no note with not found" do
    [ -> { get edit_document_note_path("SRC-7777") }, -> { patch document_note_path("SRC-7777"), params: { document: { text: "x" } } } ].each do |ask|
      ask.call
      assert_response :not_found
    end
  end

  test "sends every character to the file and back to the form" do
    text = "Massa\u2028azeda\u2029às 5h\u0085 🥖 \"aspas\" <b>&amp;</b>"
    save text
    assert_equal "#{text}\n", @note.reload.note_text
    get edit_document_note_path(@note)
    assert_equal text, css_select("textarea").sole.text.delete_prefix("\n")
  end

  # As a browser reads the box and sends it back.
  test "a note saved as it was shown records nothing, its blank lines at the end included" do
    [ "um\n\n", "\n\num\n", "um\rdois" ].each do |text|
      @note = quick_note(text)
      kept = @note.note_text
      get edit_document_note_path(@note)
      shown = Nokogiri::HTML5(response.body).at_css("textarea").text
      assert_no_difference("Event.count", text.inspect) { save shown.gsub(/\r\n?|\n/, "\r\n"), version: shown_version }
      assert_equal kept, @note.reload.note_text
    end
  end

  test "takes the owner's words from a relay, and nothing from an agent alone or the routine" do
    as("agente") { [ write(text: "outra", prov: "observado", source: "SRC-0901"), "gate_required" ] }
    as("auto-sync") { [ write(text: "outra", prov: "sistema"), "forbidden_presence" ] }
    assert_equal 1, @note.events.count

    Brain::BearerAuth.with_tokens(TOKENS) do
      get "#{document_text_path(@note)}.json", headers: { "Authorization" => "Bearer agente-relay" }
      version = response.parsed_body.dig("data", "read_version")
      write(as: "agente-relay", text: "Trocar por forno misto", read_version: version, quote: "muda a nota para forno misto", prov: "declarado")
      assert_response :success
      assert_equal @note.code, response.parsed_body.dig("data", "code")

      write(as: "agente-relay", text: "Sobre a que não leu", read_version: version, quote: "muda", prov: "declarado")
      assert_equal "validation", response.parsed_body.dig("error", "code")
    end
    assert_equal "Trocar por forno misto\n", @note.reload.note_text
    assert_predicate @note.events.order(:id).last, :by_owner?
  end

  private
    def save(text, version: nil) = patch(document_note_path(@note), params: { document: { text:, read_version: version }.compact })
    def shown_version = css_select("input[name='document[read_version]']").sole["value"]

    def write(as: @token, **body)
      patch "#{document_note_path(@note)}.json", params: body.to_json, headers: { "Authorization" => "Bearer #{as}", "Content-Type" => "application/json" }
    end

    def as(token)
      Brain::BearerAuth.with_tokens(TOKENS) do
        @token = token
        assert_equal yield.last, response.parsed_body.dig("error", "code")
      end
    end
end
