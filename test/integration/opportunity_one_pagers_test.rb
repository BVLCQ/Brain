require "test_helper"

# The opportunities' one-pagers on his Drive (P6-06c, J-05, spec/06 §7): one at a time, with his yes to that very text, in person or relayed in his
# words, and out again the same way. The agent, the Drive and its Docs are fake.
class OpportunityOnePagersTest < ActionDispatch::IntegrationTest
  include FakeOnePagers

  setup :let_agents_bring_all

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
    assert_match "Se ele estiver em Fontes, continua lá", response.body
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
    ask "page_make"
    assert_no_match DOUBT, response.body, "the revision is the one of before the writing: no text went in"
    accept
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

  test "one he emptied stays his: no Desfazer takes it, however often he asks" do
    make
    id = docs.keys.sole
    drive[id]["body"] = FakeDocBody.new
    2.times do
      remove
      assert_equal [ "falhou", false ], [ sends.last.status, drive[id]["trashed"] ]
      assert_match "não é o que o Brain deixou", outcome
    end
  end

  test "writes nothing back in one he emptied, and makes another once it is gone" do
    make
    id = docs.keys.sole
    drive[id].merge!("body" => FakeDocBody.new, "comments" => 3)
    writes = page_turns.count(:write)
    2.times do
      make
      assert_equal [ "falhou", "\n", writes ], [ sends.last.status, body.text, page_turns.count(:write) ]
      assert_match "já teve texto", outcome
    end
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-note]", /já teve texto/
    assert_select "[data-command=drive-page-make]", "Conferir e repor"

    drive.delete(id)
    make
    assert_equal [ "concluido", 1 ], [ sends.last.status, docs.size ]
  end

  test "a send taken up again writes nothing in one he emptied after it" do
    self.bends = ->(document, asked) { body.type("Outra coisa. ") if asked["requests"]; document }
    make
    assert_match "o texto não é o que você aprovou", outcome
    self.bends = nil
    drive[docs.keys.sole]["body"] = FakeDocBody.new
    again
    assert_match "já teve texto", outcome
    assert_equal "\n", body.text
  end

  test "one whose text nobody confirmed, and that is empty now, is written in again only by a yes that says so" do
    unconfirmed
    drive[docs.keys.sole]["body"] = FakeDocBody.new
    ask "page_make"
    assert_match DOUBT, response.body
    accept
    assert_equal "concluido", sends.last.status
    assert_match "caderno de encomendas", body.text
    ask "page_make"
    assert_no_match DOUBT, response.body, "a look saw the text"
  end

  test "goes on saying so after a look finds it empty, on the page and in the undo's gate" do
    unconfirmed
    drive[docs.keys.sole]["body"] = FakeDocBody.new
    self.cuts = [ :write, :before ]
    make
    self.cuts = nil
    assert_match "não sabe se o texto chegou a entrar", outcome
    refused = assert_raises(Brain::Error::Validation) { Doors::OnePager::Sending.refuse_unready(drive_door, sends.last.arguments["payload"].except("unsure", "unsettled")) }
    assert_match "mandou escrever neste one-pager e não sabe se o texto entrou, e isso não foi dito a você", refused.message
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-note]", /não sabe se o texto chegou a entrar/
    ask "page_make"
    assert_match DOUBT, response.body

    ask "page_remove", detail: nil
    assert_match "não sabe se o texto chegou a entrar. Se foi você que o esvaziou, este sim o põe na lixeira", response.body
    accept
    assert_empty docs
  end

  test "with no revision to compare, an empty one after a write is a doubt" do
    self.cuts = [ :write, :before ]
    self.bends = ->(document, asked) { [ document[:file], *document[:docs] ].compact.each { it[:revision] = nil }; document }
    make
    assert_match "não sabe se o texto chegou a entrar", outcome
    assert_no_match "o texto não entrou", outcome
  end

  test "writes in an empty one of its own only while nobody commented on it" do
    self.cuts = [ :write, :before ]
    make
    self.cuts = nil
    { 1 => "Há comentários", nil => "não conseguiu dizer" }.each do |comments, words|
      drive[docs.keys.sole]["comments"] = comments
      make
      assert_equal [ "falhou", "\n" ], [ sends.last.status, body.text ]
      assert_match words, outcome
    end
    drive[docs.keys.sole]["comments"] = 0
    make
    assert_equal "concluido", sends.last.status
  end

  test "what he typed, or a comment made, between the look and the trash keeps it" do
    make
    id = docs.keys.sole
    [ -> { body.type("Minha linha. ") }, -> { drive[id]["comments"] = 1 } ].each do |meanwhile|
      was = drive[id].dup
      looked = false
      self.bends = lambda do |document, asked|
        meanwhile.call unless looked || asked["act"]
        looked = true
        document
      end
      remove
      assert_equal [ "falhou", false ], [ sends.last.status, drive[id]["trashed"] ]
      assert_match "viu que o documento mudou", outcome
      self.bends = nil
      drive[id] = was.merge("body" => FakeDocBody.new.tap { |fresh| fresh.apply(turns.reverse.find { it[:turn] == :write }[:asked]["requests"]) })
      make detail: nil
    end
  end

  test "an empty one nobody saw Brain create has its way out on the page, and it works" do
    self.mute = true
    make
    self.mute = nil
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-note]", /não tem registro de ter criado.*Escreva nele você, ou ponha-o na lixeira do Drive e use Conferir e repor/
    assert_select "[data-command=drive-page-make]", "Conferir e repor"
    assert_select "[data-command=drive-page-remove]", 0

    drive[docs.keys.sole]["trashed"] = true
    make
    assert_equal [ "concluido", 1 ], [ sends.last.status, docs.size ]

    drive.delete(docs.keys.sole)
    self.cuts = [ :write, :before ]
    make
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-note]", /escreve nele com o seu sim/
    assert_select "[data-command=drive-page-make]", "Escrever o one-pager"
  end

  test "an empty one that took the place of Brain's is not promised a text" do
    self.bends = lambda do |document, asked|
      if asked["requests"]
        drive[asked["doc"]]["parent"] = "meu-drive-demo"
        put_doc(NAME, parent: folder)
      end
      document
    end
    make
    assert_equal "falhou", sends.last.status
    assert_match "não tem registro de ter criado", outcome
    assert_no_match "o Brain escreve nele", outcome
  end

  test "the page says the text is the one he approved only while the last look said so" do
    make
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager=there]", /Criado pelo Brain, com o texto que você aprovou/

    drive.delete(docs.keys.sole)
    self.bends = ->(document, asked) { body.type("Outra coisa. ") if asked["requests"]; document }
    make
    assert_match "o texto não é o que você aprovou", outcome
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager=there]", /Criado pelo Brain\. Agora ele é seu/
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
    assert_equal "https://drive.google.com/open?id=documento-do-dono-demo", shown["linked"]
    get "/portfolio/pastas/OPP-0091"
    assert_select "[data-one-pager=linked] a[href='https://drive.google.com/open?id=documento-do-dono-demo']"
    assert_select "[data-command=drive-page-make]", 0
    link.destroy!

    Opportunities::Opportunity.find_by!(code: CODE).update_columns(status: "entregue")
    ask "page_make"
    assert_match "já terminou", response.body
    assert_empty page_turns
  end

  test "takes one he linked for the one-pager however its address is written" do
    id = "documento-do-dono-demo"
    [ "https://docs.google.com/document/u/0/d/#{id}/edit", "https://drive.google.com/open?id=#{id}", "https://drive.google.com/file/d/#{id}/view", "docs.google.com/document/d/#{id}", "HTTPS://docs.google.com/document/d/#{id}/edit", id ].each do |ref|
      link = link_page(ref)
      ask "page_make"
      assert_match "já tem um one-pager ligado", response.body, ref
      assert_equal "https://drive.google.com/open?id=#{id}", shown["linked"], ref
      link.destroy!
    end
  end

  test "one he linked that is not on Drive is named on the page, and keeps none from being made" do
    [ "oportunidades-2026/one-pager.md", "https://padaria.example/one-pager" ].each do |ref|
      link = link_page(ref)
      assert_equal [ nil, ref ], shown.values_at("linked", "linked_elsewhere")
      get "/portfolio/pastas/#{CODE}"
      assert_select "[data-one-pager-elsewhere]", /#{Regexp.escape(ref)}.*não está no Drive.*não impede/
      assert_select "[data-command=drive-page-make]", 1
      link.destroy!
    end
    link_page "oportunidades-2026/one-pager.md"
    make
    assert_equal [ "concluido", 1 ], [ sends.last.status, docs.size ]
  end

  test "one of his linked beside Brain's own is the one that counts" do
    make
    link_page "https://docs.google.com/document/d/#{docs.keys.sole}/edit"
    assert_nil shown["linked"]
    link_page "https://drive.google.com/open?id=documento-do-dono-demo"
    assert_match "documento-do-dono-demo", shown["linked"]
  end

  test "a turn learns only the id of the Doc made, or the revision looked at" do
    make
    remove
    refused = lambda do |send, change, **turn|
      payload, approval = send.arguments.values_at("payload", "approval")
      assert_raises(ArgumentError, change.inspect) { acting_as(:owner) { Doors::AgentRun.call("opportunity_drive", payload:, approval: Approval.find(approval), rest: payload.merge(change), **turn) } }
    end
    made, removed = sends.first, sends.last
    [ { "name" => "One-pager — OPP-0091: Outro" }, { "folder" => "outra-pasta-demo" }, { "detail" => [ %w[ p outro ] ] }, { "revision" => "r1" } ].each do |change|
      refused.(made, change)
      refused.(made, change, turn: "one_pager_text")
      refused.(made, change, look: true)
    end
    [ { "doc" => "documento-do-dono-demo" }, { "seal" => "0" * 64 }, { "name" => "outro" } ].each { refused.(removed, it) }
  end

  test "what Brain learned since his yes, and would have said to him, stops it" do
    ask "page_make"
    accept run: false
    travel 1.minute
    restore_came_back
    travel 1.minute
    sends.last.execute_now
    assert_match "O que você aprovou mudou", outcome
    assert_empty page_turns
  end

  test "says before his yes that this Brain came back from a copy, or from Brain 2" do
    travel 1.minute
    restore_came_back
    ask "page_make"
    assert_match "voltou de uma cópia de 27/12/2026 10:00", response.body
    travel 1.minute
    accept
    ask "page_make"
    assert_no_match "voltou de uma cópia", response.body, "a look since saw it there"

    travel 1.minute
    Run.create!(kind: Brain2::Import::KIND, status: Run::STATUSES[:succeeded], arguments: { report: { "counts" => {} } }, **Run.last.slice(:presence, :actor_kind))
    ask "page_make"
    assert_match "importado do Brain 2 em #{Time.current.in_time_zone(Current.zone).strftime("%d/%m/%Y")}", response.body
  end

  test "asks whether his yes still stands before each write, after the look" do
    meanwhile = ->(on, &change) { self.bends = ->(document, asked) { change.call if on.(asked); document } }
    look = ->(asked) { !asked["act"] && !asked["requests"] }

    meanwhile.(look) { Opportunities::Opportunity.find_by!(code: CODE).update_columns(problem: "mudou no meio") }
    make
    assert_match "O que você aprovou mudou", outcome
    assert_equal [ :look ], page_turns

    meanwhile.(->(asked) { asked["act"] == "make" }) { acting_as(:owner) { drive_door.set_root(put("Outra", parent: "meu-drive-demo")) } }
    make
    assert_match "O pedido parou no meio", outcome
    assert_not_includes page_turns, :write
    acting_as(:owner) { drive_door.set_root(FakeDrive::ROOT) }

    self.bends = nil
    make
    meanwhile.(look) { acting_as(:owner) { Extension.find_by!(name: "opportunity_drive").turn_off } if Brain::Extensions.on?("opportunity_drive") }
    remove
    assert_match "A extensão desta porta está desligada", outcome
    assert_not_includes page_turns, :trash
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

  test "a text heavy in quotation marks, which a Windows command line has no room for, is refused before his yes" do
    ask "page_make", detail: "é" * 8_000
    assert_match "gate[ticket]", response.body
    ask "page_make", detail: '"' * 8_000
    assert_match "não cabe num pedido só", response.body
    assert_no_match "gate[ticket]", response.body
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

    page = Source.find_by!(kind: "drive-doc", key: docs.keys.sole)
    acting_as(:owner) { page.revise(enabled: false) }
    make
    assert_equal [ "concluido", false ], [ sends.last.status, page.reload.enabled ]
  end

  private
    DOUBT = "O Brain já mandou escrever neste one-pager e não sabe se o texto entrou"

    # A send whose text went in, and whose last look failed.
    def unconfirmed
      wrote = false
      self.bends = ->(document, asked) { wrote && !asked["requests"] ? { status: "falhou" } : document.tap { wrote = true if asked["requests"] } }
      make
      self.bends = nil
      assert_match "não conseguiu conferir se ele entrou", outcome
      assert_match "caderno de encomendas", body.text
    end

    def folder = drive.keys.find { drive[it]["name"].start_with?("OPP-0091") }
    def body = docs.values.sole["body"]
    def sends = Run.where(kind: "page_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def shown(code = CODE) = OpportunityDrive::ShowFolders.call("code" => code)["folders"].sole["one_pager"]
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    def link_page(ref) = acting_as(:owner) { DocLink.link(target: CODE, ref:, kind: "one-pager") }
    def restore_came_back = Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", presence: "system", actor_kind: "system", occurred_on: Current.today, particulars: { "at" => "27/12/2026 10:00" })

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
