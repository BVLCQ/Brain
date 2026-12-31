require "test_helper"

# The files he chooses or drops on Documentos (P3-12d), sent as his browser sends them: they come in as copies, the page names
# what did not, and no token has this way in. Nor has a phone, which PhoneReachTest asks through its door.
class DocumentsUploadsTest < ActionDispatch::IntegrationTest
  include DropFixtures

  setup do
    travel_to Time.utc(2026, 12, 18, 10)
    get dev_session_path
  end

  test "brings the files in, says how many, and Desfazer takes them back together" do
    send_files "contrato.pdf" => "Contrato da reforma", "ata.md" => "# Ata da obra"

    assert_redirected_to documents_path
    undo = flash[:undo]
    follow_redirect!
    assert_select "#toasts", text: /2 originais na caixa de entrada/
    assert_select "[data-drop-report]", 0
    assert_select "[data-inbox]", text: /contrato\.pdf/
    came = Original.order(:id).last(2)
    assert_equal [ "enviado" ], came.map(&:origin).uniq

    assert_equal came.map { it.events.sole.id }, undo
    post event_undo_path(undo.last), params: { together: undo[0...-1] }
    assert_equal [ "descartado" ], came.map { it.reload.status }.uniq
  end

  test "names which came in and which did not, each letter that hides written out" do
    already = acting_as(:owner) { Original.capture(io: StringIO.new("igual"), filename: "antes.md") }

    send_files "nota.md" => "a que entra", "de-novo.md" => "igual", ".env" => "SENHA=1", "\u202Efdp.master.pem" => "x"
    follow_redirect!

    assert_select "#toasts", text: /1 original na caixa de entrada/
    assert_select "[data-captured]", text: /nota\.md\s+#{Original.order(:id).last.code}/
    assert_select "[data-duplicates]", text: /de-novo\.md.*#{already.code}/m
    assert_equal [ ".env", "\\u202Efdp.master.pem" ], css_select("[data-withheld]").map { it.text.squish }
    assert_select "[data-drop-report]", text: /Este arquivo entrou na caixa de entrada/
  end

  test "says that nothing new came when nothing did" do
    send_files "de-novo.md" => originals(:manual_forno).file.download
    follow_redirect!

    assert_select "#toasts", text: /nada foi gravado de novo/
    assert_select "[data-captured]", 0
  end

  test "refuses in his words what the page would have stopped" do
    many = (1..51).to_h { [ "#{it}.md", "nota #{it}" ] }
    { {} => "escolha ao menos um arquivo", many => "são mais de 50 arquivos de uma vez; traga em partes de até 50" }.each do |files, words|
      assert_no_difference -> { Original.count } do
        files.any? ? send_files(files) : post(documents_uploads_path, params: { document: { files: [ "" ] } })
      end
      assert_redirected_to documents_path
      assert_equal words, flash[:alert]
    end
  end

  test "takes a text in a file's place, or a day that is none, for nothing" do
    post documents_uploads_path, params: { document: { files: [ "/etc/hosts" ] } }
    assert_equal "escolha ao menos um arquivo", flash[:alert]

    post documents_uploads_path, params: { document: { files: [ upload("nota.md", "nota") ], modified: [ "ontem" ] } }
    assert_equal Time.current, Original.order(:id).last.captured_at
    post documents_uploads_path, params: { document: { files: [ upload("outra.md", "outra") ], modified: [ "1765800000000" ] } }
    assert_equal Time.utc(2025, 12, 15, 12), Original.order(:id).last.captured_at
  end

  test "has no way in for a token, whatever its scopes, nor for a form of another page" do
    Brain::BearerAuth.with_tokens("agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] }, "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ] }) do
      %w[ agente-relay auto-sync ].each do |token|
        assert_no_difference -> { Original.count } do
          post documents_uploads_path(format: :json), params: { document: { files: [ upload("nota.md", "nota") ] }, quote: "traz a nota" }, headers: { "Authorization" => "Bearer #{token}" }
        end
        assert_response :forbidden
        assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
      end
    end
    assert_empty Brain::Commands::Catalog.declarations.select { it.controller_path == "documents/uploads" }

    with_forgery_protection do
      assert_no_difference(-> { Original.count }) { send_files "nota.md" => "nota" }
      get documents_path
      token = css_select("form[action='#{documents_uploads_path}'] input[name=authenticity_token]").sole["value"]
      assert_difference(-> { Original.count }) { post documents_uploads_path, params: { authenticity_token: token, document: { files: [ upload("nota.md", "nota") ] } } }
    end
  end

  test "keeps the files' names out of the log" do
    log = info_log { send_files "zuleica.md" => "nota", "zuleica.pem" => "x" }

    assert_match(/UploadsController#create/, log)
    assert_no_match(/zuleica/, log)
  end

  test "says that a file chosen here is a copy, and that Mover is for the paths" do
    get documents_path

    assert_select "[data-drop] button[aria-keyshortcuts=e]", text: "Escolher arquivos"
    assert_select "[data-drop]", text: /O Brain guarda uma cópia, e o original fica onde está\. São até 50 arquivos e 1 GB de uma vez\./
    assert_select "[data-drop] h3", text: "Pelo caminho, para trazer uma pasta ou mover o original"
    assert_select "[data-drop-zone-too-many-bytes-value^='os arquivos passam de 1 GB']"
  end

  private
    def upload(name, text) = Rack::Test::UploadedFile.new(StringIO.new(text), "application/octet-stream", original_filename: name)

    def send_files(files)
      post documents_uploads_path, params: { document: { files: files.map { |name, text| upload(name, text) } } }
    end

    def with_forgery_protection
      allowed, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = allowed
    end

    # What the log keeps at production's level.
    def info_log(&)
      written = StringIO.new
      logger = ActiveSupport::Logger.new(written, level: :info)
      Rails.logger.broadcast_to(logger)
      yield
      written.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end
end
