require "test_helper"

# The opportunities' one-pagers on his Drive (P6-06c, J-05, spec/06 §7): one at a time, with his yes to that very text, in person or relayed in his
# words, and out again the same way. The agent, the Drive and its Docs are fake.
class OpportunityOnePagersTest < ActionDispatch::IntegrationTest
  include FakeOnePagers

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE = "OPP-0091"
  NAME = "One-pager — OPP-0091: Encomendas de Natal por mensagem"
  DETAIL = "## Proposta\r\nUm caderno de encomendas 🥐 no balcão.\r\n- anotar na hora\r\n- conferir à noite".freeze

  setup do
    open_the_drive
    ask "make", detail: nil
    accept "folder_send"
    turns.clear
  end

  test "makes it with his yes to exactly that text, which he reads first, and puts it in the trash with another" do
    ask "page_make"
    assert_response :unprocessable_content
    assert_empty sends
    assert_select "[data-gate-payload] li" do |lines|
      text = lines.map(&:text)
      [ "OPP-0091: Encomendas de Natal por mensagem", "Área: Atendimento", "Problema: as encomendas de Natal chegam por telefone e se perdem no caderno do balcão", "Sugestão: não consta", "Proposta", "• anotar na hora" ].each { assert_includes text, it }
    end
    assert_select "[data-document-notes]", /Cria na pasta desta oportunidade o Documento do Google .#{NAME}/
    assert_select "[data-document-destination]", /a pasta #{folder} do seu Drive, pelo agente Claude Code/

    accept
    assert_equal [ :look, :create, :write, :look ], page_turns
    assert_equal [ [ NAME, folder, false ] ], docs.values.map { it.values_at("name", "parent", "trashed") }
    assert_match "Um caderno de encomendas 🥐 no balcão.", body.text
    assert_equal "Atendimento", body.in_range("brain:area")
    assert_equal "O seu agente diz que o one-pager está lá, com o texto que você aprovou.", outcome
    assert_equal [ "there", true, false ], shown.values_at("state", "made_by_brain", "unsure")
    assert_equal [ [ "drive", FakeDrive::ROOT ], [ "drive-doc", docs.keys.sole ] ], Source.where(kind: %w[ drive drive-doc ]).order(:kind).pluck(:kind, :key)

    ask "page_remove", detail: nil
    assert_match "Põe na lixeira do Drive o one-pager", response.body
    assert_match "sem comentário nem sugestão", response.body
    assert_match "não vê uma imagem que você pôs", response.body, "what the comparison misses is said before his yes"
    accept
    assert_empty docs
    assert_equal [ :look, :trash, :look ], page_turns.last(3)
    assert_equal [ "none", nil ], shown.values_at("state", "remove")
    assert_equal %w[ door_setting_page_asked door_setting_page_trash_asked ], Event.where("action LIKE 'door_setting_page%'").order(:id).pluck(:action)
    # What undoes either is on Pastas no Drive, so no line says that there is no undo.
    get activity_path
    assert_select "[data-undo-elsewhere=told] a[href='/portfolio/pastas']", text: /one-pager/, count: 2
    assert_select "[data-irreversible]", text: /one-pager/, count: 0
  end

  test "uses a one-pager that was there, however its name is written, and never writes in it nor takes it out" do
    [ "one pager opp 91", "[Done] One-Pager OPP-0091", "ONE–PAGER — opp-0091: outro título" ].each do |name|
      drive.reject! { |_, it| it["body"] }
      his = put_doc(name, parent: folder, text: "Meu texto")
      make
      assert_equal [ his ], docs.keys, name
      assert_equal "Meu texto\n", docs[his]["body"].text
      assert_match "Já havia ali um one-pager", outcome
      assert_equal [ "there", false, nil ], shown.values_at("state", "made_by_brain", "remove"), name
    end
    assert_empty Source.where(kind: "drive-doc"), "Fontes lists what the door made"
  end

  test "an empty one that Brain did not create is not written in" do
    his = put_doc(NAME, parent: folder)
    make
    assert_equal [ "falhou", "\n" ], [ sends.last.status, docs[his]["body"].text ]
    assert_match "não tem registro de ter criado", outcome
    assert_not_includes page_turns, :write
  end

  test "another opportunity's one-pager, a file and a folder with the name are not this one's" do
    put_doc "One-pager — OPP-0910: outra", parent: folder
    put "One-pager OPP-0091.pdf", parent: folder, file: true
    make
    assert_equal 1, docs.values.count { it["name"] == NAME }
    assert_equal "concluido", sends.last.status
  end

  test "makes none and picks none when there are two" do
    2.times { put_doc "#{NAME} (cópia)", parent: folder }
    make
    assert_equal [ "falhou", 2, "many" ], [ sends.last.status, docs.size, shown["state"] ]
    assert_match "mais de um one-pager", outcome
  end

  test "one cut after the creation is finished in the same Doc: taken up again" do
    self.cuts = [ :write, :before ]
    make
    assert_equal [ "falhou", 1, "\n" ], [ sends.last.status, docs.size, body.text ]
    assert_match "o texto não entrou", outcome
    assert_equal "empty", shown["state"]

    again
    assert_match "o texto não entrou", outcome
    assert_equal 1, page_turns.count(:write), "asked to write once under one yes"

    self.cuts = nil
    make
    assert_equal [ 1, "concluido", 1 ], [ docs.size, sends.last.status, page_turns.count(:create) ]
    assert_match "caderno de encomendas", body.text
  end

  test "a creation nobody confirmed leaves an empty Doc that Brain does not call its own, and makes no second" do
    [ -> { self.cuts = [ :create, :after ] }, -> { self.mute = true } ].each do |fails|
      drive.reject! { |_, it| it["body"] }
      turns.clear
      fails.call
      make
      assert_equal [ "falhou", 1, "\n" ], [ sends.last.status, docs.size, body.text ]
      assert_match "não tem registro de ter criado", outcome
      assert_not_includes page_turns, :write
      self.cuts = self.mute = nil
      make
      assert_equal [ "falhou", 1, 1 ], [ sends.last.status, docs.size, page_turns.count(:create) ]
    end
  end

  test "a cut after the text went is there for the look, as he approved it" do
    self.cuts = [ :write, :after ]
    make
    assert_equal [ "concluido", "O seu agente diz que o one-pager está lá, com o texto que você aprovou." ], [ sends.last.status, outcome ]
  end

  test "a Doc that Drive's search does not have yet is found by its id, and never created twice" do
    self.late = true
    make
    assert_equal [ "concluido", 1, 1 ], [ sends.last.status, docs.size, page_turns.count(:create) ]

    self.bends = ->(document, asked) { asked["act"] == "make" ? { status: "falhou" } : document }
    make detail: "Outro"
    assert_equal 1, docs.size
  end

  test "when nobody knows whether it was created, says so and asks for no other by itself" do
    self.late = true
    self.mute = true
    make
    assert_equal [ "falhou", true ], [ sends.last.status, shown["unsure"] ]
    assert_match "não sabe se o one-pager foi criado", outcome
    again
    assert_equal 1, page_turns.count(:create)

    ask "page_make"
    assert_match "O Brain já pediu este one-pager e não sabe se ele foi criado", response.body
  end

  test "a text that is not what he approved is no success, and what was changed since is not Brain's to undo" do
    self.bends = ->(document, asked) { drive[asked["doc"]]["body"].type("Outra coisa. ") if asked["requests"]; document }
    make
    assert_equal "falhou", sends.last.status
    assert_match "o texto não é o que você aprovou", outcome

    self.bends = nil
    remove
    assert_match "não é o que o Brain deixou", outcome
    assert_equal 1, docs.size
  end

  test "leaves the one that he moved, renamed, wrote in or that somebody commented on" do
    make
    id = docs.keys.sole
    { "outro lugar" => { "parent" => "meu-drive-demo" }, "outro nome" => { "name" => "One-pager OPP-0091 final" }, "não é o que o Brain deixou" => { "body" => FakeDocBody.new("Meu") },
      "Há comentários" => { "comments" => 1 }, "Há comentários ou" => { "suggestions" => true }, "não conseguiu dizer" => { "comments" => nil } }.each do |words, change|
      was = drive[id].dup
      drive[id].merge!(change)
      ask "page_remove", detail: nil
      accept
      assert_equal [ "falhou", false ], [ sends.last.status, drive[id]["trashed"] ], words
      assert_match words, outcome
      drive[id] = was
      make detail: nil
      assert_equal "concluido", sends.last.status
    end
  end

  test "makes no other while the one it knew is somewhere else, and another once it is gone" do
    make
    id = docs.keys.sole
    drive[id]["parent"] = "meu-drive-demo"
    make
    assert_equal [ "falhou", 1 ], [ sends.last.status, docs.size ]
    assert_match "ele é seu", outcome

    drive.delete(id)
    make
    assert_equal [ "concluido", 1 ], [ sends.last.status, docs.size ]
  end

  test "a blank Detalhamento is the last he approved, and there is none to begin with" do
    ask "page_make", detail: ""
    assert_match "Escreva o Detalhamento", response.body
    assert_no_match "gate[ticket]", response.body

    make
    drive.delete(docs.keys.sole)
    make detail: ""
    assert_match "caderno de encomendas", body.text
  end

  test "needs the folder, and takes none of an opportunity that ended or that has a one-pager of his" do
    ask "page_make", code: "OPP-0092"
    assert_match "Crie a pasta em Pastas no Drive primeiro", response.body

    link = acting_as(:owner) { DocLink.link(target: "OPP-0091", ref: "https://docs.google.com/document/d/documento-do-dono-demo/edit", kind: "one-pager") }
    ask "page_make"
    assert_match "já tem um one-pager ligado", response.body
    assert_equal "https://docs.google.com/document/d/documento-do-dono-demo/edit", shown["linked"]
    get "/portfolio/pastas/OPP-0091"
    assert_select "[data-one-pager=linked] a[href='https://docs.google.com/document/d/documento-do-dono-demo/edit']"
    assert_select "[data-command=drive-page-make]", 0
    link.destroy!

    Opportunities::Opportunity.find_by!(code: CODE).update_columns(status: "entregue")
    ask "page_make"
    assert_match "já terminou", response.body
    assert_empty page_turns
  end

  test "stops when the opportunity changed after his yes, and once the Doc is there writes what he approved" do
    ask "page_make"
    accept run: false
    Opportunities::Opportunity.find_by!(code: CODE).update_columns(problem: "outro problema")
    sends.last.execute_now
    assert_match "O que você aprovou mudou", outcome
    assert_empty docs

    self.bends = lambda do |document, asked|
      acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).update_columns(problem: "mudou no meio") } if asked["act"] == "make"
      document
    end
    make
    assert_equal "concluido", sends.last.status
    assert_match "outro problema", body.text
  end

  test "writes each code with its title beside it, and an address as it is" do
    task = Task.first
    make detail: "Depende de #{task.code}, de OPP-0092 e de TASK-9999: https://padaria.example/#{task.code}"
    assert_match "Depende de #{task.code}: #{task.title}, de OPP-0092: Lembrete automático do levain e de TASK-9999: https://padaria.example/#{task.code}", body.text
  end

  test "a text longer than one request takes is refused before his yes, and nothing is cut" do
    ask "page_make", detail: "é" * 10_000
    accept
    assert_match "é" * 10_000, body.text

    Opportunities::Opportunity.find_by!(code: CODE).update_columns(problem: "a" * 2000, suggestion: "b" * 2000, gain: "c" * 2000)
    ask "page_make", detail: "# é\n" * 2_500
    assert_match "não cabe num pedido só", response.body
    assert_no_match "gate[ticket]", response.body

    get "/opportunity_drive/page_make?code=#{CODE}", headers: { "Accept" => "text/html" }
    assert_select "textarea[name=detail]:not([maxlength])", 1, "a browser cuts a paste at a maxlength, in silence"
    ask "page_make", detail: "é" * 10_001
    assert_response :unprocessable_content
    assert_no_match "gate[ticket]", response.body
    assert_select("textarea[name=detail]") { |field| assert_equal "é" * 10_001, field.text.strip }
  end

  test "takes a relay with his literal words and the digest of the text he saw, which the refusal of any other brings" do
    refused = call_as(:agent, detail: "Um caderno.", quote: "aprovo")["error"]
    assert_match "Mostre ao dono", refused["message"]
    assert_includes refused["shows"], "Um caderno."
    assert_empty sends

    assert_equal "gate_required", call_as(:agent, detail: "Um caderno.", digest: refused["digest"], quote: "pode ser").dig("error", "code")
    assert_match "Mostre ao dono", call_as(:agent, detail: "Outro caderno.", digest: refused["digest"], quote: "aprovo").dig("error", "message")
    assert_equal "forbidden_presence", call_as(:unattended, detail: "Um caderno.", digest: refused["digest"]).dig("error", "code")

    Run.find(call_as(:agent, detail: "Um caderno.", digest: refused["digest"], quote: "aprovo").dig("data", "run")).execute_now
    assert_match "Um caderno.", body.text
  end

  test "keeps no title nor text of what is on his Drive, and writes none in the log" do
    put_doc "One-pager OPP-0091 segredo-do-forno", parent: folder, text: "receita-secreta"
    log = StringIO.new
    Rails.logger.broadcast_to(logger = ActiveSupport::Logger.new(log))
    make detail: "texto-do-dono"
    Rails.logger.stop_broadcasting_to(logger)

    assert_no_match(/segredo-do-forno|receita-secreta/, Doors::Attempt.all.map { it.attributes.to_json }.join)
    assert_no_match(/segredo-do-forno|receita-secreta/, log.string)
    assert_no_match(/"detail"=>"texto-do-dono"/, log.string)
  end

  test "one yes goes at a time with the folder's, and the folder with the one-pager inside stays" do
    ask "page_make"
    accept run: false
    ask "remove", detail: nil
    assert_match "em andamento", response.body
    sends.last.execute_now

    ask "remove", detail: nil
    accept "folder_send"
    assert_match "desfaça-o antes", Run.where(kind: "folder_send").last.steps.sole.message
    assert_not drive[folder]["trashed"]
  end

  test "a source he took off Fontes does not come back, and one he turned off stays off" do
    make
    acting_as(:owner) { Source.find_by!(kind: "drive").remove }
    drive.delete(docs.keys.sole)
    make
    assert_not Source.exists?(kind: "drive")
    assert_equal 2, Source.where(kind: "drive-doc").count
  end

  private
    def folder = drive.keys.find { drive[it]["name"].start_with?("OPP-0091") }
    def body = docs.values.sole["body"]
    def sends = Run.where(kind: "page_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def shown(code = CODE) = OpportunityDrive::ShowFolders.call("code" => code)["folders"].sole["one_pager"]
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    def ask(act, code: CODE, detail: DETAIL)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code:, detail: }.compact).dup, headers: PAGE
      @act = act
    end

    def accept(kind = "page_send", run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).last.execute_now if run
    end

    def make(detail: DETAIL)
      ask("page_make", detail:)
      accept
    end

    def remove
      ask "page_remove", detail: nil
      accept
    end

    def again
      assert acting_as(:owner) { sends.last.retry }
      sends.last.execute_now
    end

    def call_as(presence, **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/page_make.json", params: { code: CODE, **body }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
