require "test_helper"

# The drop zone's command (P3-12, E-16): `inbox.capture` copies the owner's files into Brain. Both faces answer the same
# model call, and every presence is held to it: the owner, in person or relayed; an agent alone and an unattended run
# never point Brain at paths.
class DocumentsWritesTest < ActionDispatch::IntegrationTest
  include DropFixtures

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    @root = drop_folder
    @file = @root.join("contrato.pdf")
    File.write(@file, "Contrato da reforma da padaria")
    @folder = @root.join("notas")
    Dir.mkdir(@folder)
    @nota = @folder.join("nota.md")
    File.write(@nota, "# Nota da obra")
  end

  test "copies from the owner's form, leaves the files where they are and offers Desfazer" do
    sign_in

    post documents_captures_path, params: { document: { paths: [ @file.to_s, @folder.to_s ] } }

    assert_redirected_to documents_path
    assert_equal [ "copiado", "copiado" ], Original.where(origin: "copiado").order(:id).pluck(:origin)
    assert File.exist?(@file.to_s), "a copy leaves the original where it was"
    assert File.exist?(@nota.to_s)

    follow_redirect!
    assert_select "#toasts", text: /2 originais na caixa de entrada/
    assert_select "[data-inbox] [data-document]", count: 4
  end

  test "names the duplicates and the links it skipped, and Cancelar o envio takes the drop back whole" do
    @link = @root.join("atalho")
    File.symlink(@file, @link)
    sign_in
    acting_as(:owner) do
      Original.capture(io: StringIO.new(File.read(@file)), filename: "contrato.pdf")
    end
    stored = Original.count

    post documents_captures_path, params: { document: { paths: [ @file.to_s, @link.to_s, @nota.to_s ] } }
    follow_redirect!

    assert_select "[data-drop-report]"
    assert_select "[data-duplicates]", text: /tem o mesmo conteúdo de/
    assert_select "[data-duplicates]", text: /SRC-\d+/
    assert_select "a", text: "Ligar ao existente"
    assert_select "button", text: "Cancelar o envio"
    assert_select "[data-skipped]", text: @link.to_s
    assert_equal stored + 1, Original.count, "the duplicate is not stored again"

    undo = Original.order(:id).last.events.where(action: "original_captured").sole
    post event_undo_path(undo.id)
    assert_redirected_to root_path
    assert_equal "descartado", Original.order(:id).last.reload.status
    assert File.exist?(@nota.to_s), "a copy's undo takes no file away"
  end

  test "the model's word reaches the owner's page as a toast, never an error page" do
    sign_in

    post documents_captures_path, params: { document: { paths: [ @root.join("ausente.pdf").to_s ] } }

    assert_redirected_to documents_path
    follow_redirect!
    assert_select "[data-missing]", text: @root.join("ausente.pdf").to_s
    assert_select "#toasts", text: /Nada trazido: veja o motivo de cada um/

    post documents_captures_path, params: { document: { paths: [ @root.join("vazia").tap(&:mkpath).to_s ] } }
    follow_redirect!
    assert_select "#toasts", text: /Nada trazido: não havia o que trazer nesses caminhos/
    assert_select "[data-drop-report]", count: 0
  end

  # After Cancelar o envio they are in no inbox. An agent alone never brings back what the owner discarded (#70).
  test "says that files sent again are originals he had discarded, and one press brings them all back" do
    sign_in
    paths = [ @file.to_s, @nota.to_s ]
    post documents_captures_path, params: { document: { paths: } }
    captured = Original.where(origin: "copiado").order(:id).to_a
    events = captured.map { it.events.sole.id }
    post event_undo_path(events.last), params: { together: [ events.first ] }

    post documents_captures_path, params: { document: { paths: } }
    follow_redirect!
    assert_select "#toasts", text: /2 já estavam no Brain, em originais descartados: nada foi gravado de novo/
    assert_select "[data-discarded]", count: 2
    form = css_select("form:has([data-command=bring-back])").sole

    as_token("agente-relay") { post_json documents_captures_path, paths: [ @file.to_s ], quote: "traz o contrato" }
    discarded = response.parsed_body.dig("data", "discarded")
    assert_equal [ captured.first.code ], discarded.pluck("code")
    as_token("agente") { post_json event_undo_path(discarded.sole["event"]) }
    assert_response :forbidden
    assert_equal %w[ descartado descartado ], captured.map { it.reload.status }

    sign_in
    post form["action"], params: { together: form.css("[name='together[]']").map { it["value"] } }
    assert_equal %w[ inbox inbox ], captured.map { it.reload.status }
  end

  test "answers both faces as the owner, and records the relay's quote" do
    sign_in
    post "#{documents_captures_path}.json", params: { paths: [ @file.to_s ] }, headers: { "Accept" => "application/json" }
    assert_response :success
    assert_equal "copiado", Original.order(:id).last.origin

    as_token("agente-relay") do
      assert_difference -> { Original.count }, 1 do
        post_json documents_captures_path, paths: [ @nota.to_s ], quote: "traz as notas da obra"
      end
    end
    assert_response :success
    original = Original.order(:id).last
    assert_equal "copiado", original.origin
    event = original.events.where(action: "original_captured").sole
    assert_equal [ "agent", "declarado", "chat", "traz as notas da obra" ],
      [ event.presence, event.prov, event.source, event.quote ]
    assert File.exist?(@nota.to_s)
  end

  test "refuses an agent alone, an unattended run and a read token" do
    as_token("agente") do
      post_json documents_captures_path, paths: [ @file.to_s ]
      assert_response :forbidden
      assert_equal "gate_required", response.parsed_body["error"]["code"]
    end

    as_token("auto-sync") do
      post_json documents_captures_path, paths: [ @file.to_s ]
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body["error"]["code"]
    end

    as_token("leitura") do
      post_json documents_captures_path, paths: [ @file.to_s ]
      assert_response :forbidden
      assert_equal "forbidden_presence", response.parsed_body["error"]["code"]
    end

    assert_empty Original.where(origin: "copiado"), "nothing was stored"
    assert File.exist?(@file.to_s)
  end

  test "judges the paths like any list: capped, bounded, from one place" do
    sign_in
    many = Array.new(51) { |n| @root.join("arquivo-#{n}.txt").to_s }
    post documents_captures_path, params: { document: { paths: many } }
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /O parâmetro paths passa de 50 itens/

    post documents_captures_path, params: { document: { paths: [ "x" * 1_001 ] } }
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /O parâmetro paths\/0 passa de 1000 caracteres/
  end

  test "refuses a blank drop in Brain's words, on both faces" do
    sign_in
    post documents_captures_path, params: { document: { paths: [ "", " " ] } }
    assert_redirected_to documents_path
    follow_redirect!
    assert_select "#toasts .alert", text: /diga o que trazer/

    as_token("agente-relay") do
      post_json documents_captures_path, paths: [], quote: "traz nada"
      assert_response :unprocessable_content
      assert_match "diga o que trazer", response.parsed_body["error"]["message"]
    end
  end

  test "reports fifty files of long paths whole, with only an id in the cookie, once" do
    sign_in
    folder, files, = fifty_long_paths

    post documents_captures_path, params: { document: { paths: [ File.dirname(folder.to_s, 3) ] } }

    assert_redirected_to documents_path
    assert_match(/\A\h{32}\z/, flash[:drop_report])
    follow_redirect!
    assert_response :success
    assert_select "#toasts", text: /1 original na caixa de entrada/
    assert_equal files.map(&:to_s).sort, css_select("[data-duplicates] .break-all").map(&:text).sort
    assert_select "[data-drop-report] button", text: "Cancelar o envio"
    assert_empty Original::Shelf.workroom.join("relatorios").children, "the page read it, and it is gone"

    get documents_path
    assert_select "[data-drop-report]", count: 0
  end

  test "shows the report on the page of a Brain with no document yet" do
    sign_in
    Original::Listing.class_eval { alias_method :counts_before, :counts; define_method(:counts) { { inbox: 0, all: 0 } } }

    post documents_captures_path, params: { document: { paths: [ @root.join("ausente.md").to_s ] } }
    follow_redirect!

    assert_select "[data-documents-empty]"
    assert_select "[data-missing]", text: @root.join("ausente.md").to_s
  ensure
    Original::Listing.class_eval { alias_method :counts, :counts_before; remove_method :counts_before }
  end

  test "answers an agent every list, capped, with its whole count" do
    200.times { File.symlink("nada", @folder.join("link-#{it}")) }
    closed = drop_file(@folder.join("fechada.md"), mode: 0o000)
    key = drop_file(@folder.join("master.key"))
    absent = @root.join("ausente.md").to_s

    as_token("agente-relay") do
      post_json documents_captures_path, paths: [ @folder.to_s, absent ], quote: "ok"
      assert_response :success
      data = response.parsed_body["data"]
      assert_equal 50, data["skipped"].size
      assert_equal({ "skipped" => 200, "missing" => 1, "withheld" => 1 }, data["counts"].slice("skipped", "missing", "withheld"))
      assert_equal [ [ absent ], [ key.to_s ], [], [] ], data.values_at("missing", "withheld", "restored", "changed")
      assert_equal [ closed.to_s ], data["failed"] unless closed.readable?
      assert_operator response.body.bytesize, :<, 20_000
    end
  end

  # His ruling (#70): no undo of what he did, nor of what he undid, by anyone who is not him.
  test "never lets an agent alone or an unattended run undo the owner's copy, nor bring back one he cancelled" do
    sign_in
    post documents_captures_path, params: { document: { paths: [ @file.to_s, @nota.to_s ] } }
    kept, cancelled = Original.where(origin: "copiado").order(:id)
    post event_undo_path(cancelled.events.sole.id)

    { "agente" => "gate_required", "auto-sync" => "forbidden_presence" }.each do |token, code|
      { kept => "inbox", cancelled => "descartado" }.each do |original, status|
        as_token(token) { post_json event_undo_path(original.events.order(:id).last.id), prov: "observado", source: "SRC-0901" }
        assert_equal [ code, status ], [ response.parsed_body["error"]["code"], original.reload.status ]
      end
    end
  end

  test "never brings an agent a key or a hidden file, whatever words it says the owner said" do
    [ ".env", "id_rsa", ".ssh/config" ].each { drop_file(@root.join(it), "não é para ler") }

    as_token("agente-relay") do
      [ ".env", "id_rsa", ".ssh/config", ".ssh" ].each do |name|
        assert_no_difference -> { Original.count } do
          post_json documents_captures_path, paths: [ @root.join(name).to_s ], quote: "ok"
        end
        assert_equal [ "validation", "paths" ], response.parsed_body["error"].values_at("code", "field")
      end
    end
  end

  # apps/brain #86: the row of an upload that failed is no file.
  test "never tells the owner that Brain has a file it lost: stores it again, and says so" do
    sign_in
    original = acting_as(:owner) { Original.capture(io: StringIO.new(@nota.read), filename: "nota.md") }
    File.delete(ActiveStorage::Blob.service.path_for(original.file.key))

    post documents_captures_path, params: { document: { paths: [ @nota.to_s ] } }
    follow_redirect!

    assert_select "#toasts", text: /O arquivo de 1 original faltava no Brain e foi guardado de novo/
    assert_select "[data-duplicates]", count: 0
    assert_select "[data-restored]", text: /#{@nota}\s+#{original.code}/
    assert_equal @nota.read, original.reload.file.download
  end

  # --- where the owner's paths go (pitfall 58) ------------------------------------------------------------------------

  test "keeps the owner's paths out of the log and of the activity drawer" do
    sign_in
    log = StringIO.new
    before, Rails.logger = Rails.logger, ActiveSupport::TaggedLogging.new(Logger.new(log))
    ActionController::Base.logger, controllers = Rails.logger, ActionController::Base.logger

    post documents_captures_path, params: { document: { paths: [ @nota.to_s ] } }
    follow_redirect!
    get activity_path
    page = response.body
    hidden = drop_file(@folder.join(".env"), "não é para ler")
    post documents_captures_path, params: { document: { paths: [ hidden.to_s ] } }
    assert_match hidden.to_s, flash[:alert], "he is told which path was refused, and the log is not"
    as_token("agente-relay") { post_json documents_captures_path, paths: [ hidden.to_s ], quote: "ok" }
    assert_match hidden.to_s, response.parsed_body["error"]["message"]

    assert_match(/"paths"=>"\[FILTERED\]"|"paths" => "\[FILTERED\]"/, log.string)
    assert_no_match @folder.to_s, log.string
    assert_no_match @folder.to_s, page
  ensure
    Rails.logger = before
    ActionController::Base.logger = controllers
  end

  private
    # Forty-nine files of long paths, all already in Brain, and one new: the list no session cookie holds.
    def fifty_long_paths
      folder = drop_folder.join(*Array.new(4) { "uma pasta de nome bem comprido #{it} #{"x" * 150}" })
      acting_as(:owner) { Original.capture(io: StringIO.new("repetido"), filename: "repetido.md") }
      files = Array.new(49) { drop_file(folder.join("#{it}-#{"y" * 150}.txt"), "repetido") }
      [ folder, files, drop_file(folder.join("nova.txt"), "nova") ]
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

    def post_json(path, **body)
      post "#{path}.json", params: body.to_json, headers: token_headers
    end

    def token_headers
      { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end
end
