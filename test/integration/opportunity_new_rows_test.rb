require "test_helper"

# The rows a version of Brain brought after a one-pager was written, put in it with his yes to exactly them (P6-06k, J-05, spec/06 §7): only in the one Brain made and wrote, while its
# whole text is as Brain left it. The agent, the Drive and its Docs are fake.
class OpportunityNewRowsTest < ActionDispatch::IntegrationTest
  include FakeOnePagers, QueryCounting

  setup :let_agents_bring_all

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE = "OPP-0091"

  setup { open_the_drive }

  test "puts the row in its place with his yes to the exact text, marked as the others, and keeps it in step from then on" do
    older "evolucao"
    left = body.text
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-lacking]", /Evolução da solução.*com o seu sim/m
    assert_select "[data-command=drive-page-add-rows]", "Acrescentar ao Resumo"

    his { revise(suggestion: "um caderno 🥐") }
    sync
    change_status "priorizada"
    turns.clear
    ask_for_rows
    assert_response :unprocessable_content
    assert_empty turns
    told = "#{Current.today.strftime("%d/%m/%Y")} · Triagem → priorizada"
    assert_equal [ "Evolução da solução", "Abaixo de: Sugestão", told ], css_select("[data-gate-payload] li").map(&:text)
    assert_select "[data-document-notes]", /Não tem Desfazer no Brain/

    accept
    assert_equal [ "concluido", [ :look_rows, :sync, :look_rows ] ], [ sends.last.status, page_turns ], outcome
    assert_equal "O seu agente diz que as linhas novas estão no documento, como você aprovou: Evolução da solução. E que não achou outra mudança no texto do corpo, nem nas sugestões, depois de escrever. Cabeçalho, rodapé e notas de rodapé, ele não olhou.", outcome
    assert_equal told, row("evolucao")
    assert_equal [ "Sugestão", "Evolução da solução", "Ganho esperado" ], body.bold.then { |labels| labels[labels.index("Sugestão"), 3] }
    assert_equal squeezed(left).sub("Sugestãonãoconsta", "Sugestãoumcaderno🥐Evoluçãodasolução#{squeezed(told)}"), squeezed(body.text)
    assert_equal "door_setting_page_rows_asked", Event.where("action LIKE 'door_setting_page%'").order(:id).last.action

    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-lacking], [data-command=drive-page-add-rows]", 0
    change_status "piloto"
    sync
    assert_match "piloto", row("evolucao").downcase
    ask "page_remove"
    accept
    assert_empty docs, "Desfazer takes it, with the row"
  end

  test "puts more than one at a time, the first of the table, one below another, and the last" do
    older "problema", "sugestao", "evolucao", "arquivos"
    add
    assert_equal "concluido", sends.last.status, outcome
    assert_equal 11, body.marked.size
    assert_equal [ "Problema", "Sugestão", "Evolução da solução", "Ganho esperado", "Prioridade", "Relacionado", "Arquivos relacionados" ], body.bold.last(7)
    assert_empty shown["lacking"]
    assert_empty shown["apart"]
  end

  test "writes nothing in a document whose text is not as Brain left it, or with something of his on the Resumo, and says why" do
    { -> { body.type_at_end "Minha linha." } => "não é mais o que o Brain deixou", -> { body.type_in "brain:problema", "MEU " } => "são suas", -> { body.unname "brain:ganho" } => "são suas",
      -> { drive[doc]["marks"] = { "brain:problema" => { comments: 1 } } } => "há comentário ou sugestão em aberto", -> { drive[doc]["marks"] = { "brain:area" => { suggestions: true } } } => "há comentário ou sugestão em aberto",
      -> { drive[doc]["resumo"] = { comments: 1 } } => "há comentário ou sugestão em aberto", -> { drive[doc]["resumo"] = { suggestions: true } } => "há comentário ou sugestão em aberto",
      -> { drive[doc]["unplaced"] = 1 } => "há comentário ou sugestão em aberto" }.each do |his, why|
      older "evolucao"
      his.call
      left = body.text
      add
      assert_equal [ "falhou", left, [ :look_rows ] ], [ sends.last.status, body.text, page_turns ], why
      assert_match why, outcome

      get "/portfolio/pastas/#{CODE}"
      assert_select "[data-one-pager-lacking]", /#{why}/
      assert_select "[data-command=drive-page-add-rows]", 0
      assert_equal [ [ "Evolução da solução" ], nil ], shown.values_at("lacking", "add_rows"), why
      assert_match why, shown["barred"]
      ask_for_rows
      assert_match why, response.body
      drive.delete doc
    end
  end

  test "is offered again once the document is as Brain left it, and a look said so" do
    older "evolucao"
    body.type_at_end "Minha linha."
    add
    assert_equal "falhou", sends.last.status
    body.erase "Minha linha."
    sync
    assert_equal "concluido", sends.last.status, outcome
    assert_nil shown["barred"]
    add
    assert_equal "concluido", sends.last.status, outcome
  end

  test "is no way into one that is somebody else's: linked, in the trash, emptied, moved, or in the place of Brain's" do
    older "evolucao"
    id = doc
    acting_as(:owner) { DocLink.link(target: CODE, ref: "https://docs.google.com/document/d/documento-do-dono-demo/edit", kind: "one-pager") }
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-lacking], [data-command=drive-page-add-rows]", 0
    assert_match "quem põe é você", response.body
    ask_for_rows
    assert_match "que ele mesmo criou e escreveu", response.body
    DocLink.where(target_code: CODE).destroy_all

    { -> { drive[id]["trashed"] = true } => "não está mais na pasta", -> { drive[id]["name"] = "Meu documento" } => "está em outro lugar", -> { drive[id]["body"] = FakeDocBody.new } => "vazio" }.each do |his, said|
      was = drive[id].dup
      his.call
      left = drive[id]["body"].text
      add
      assert_equal [ "falhou", left, false ], [ sends.last.status, drive[id]["body"].text, page_turns.include?(:sync) ], said
      assert_match said, outcome
      ask_for_rows
      assert_match "que ele mesmo criou e escreveu", response.body
      drive[id] = was
      ask "page_make", detail: DETAIL
      accept
      sync
      turns.clear
    end

    drive[id]["trashed"] = true
    his = put_doc("One-pager — OPP-0091: meu", parent: folder, text: "Meu")
    add
    assert_match "agora é outro", outcome
    assert_equal "Meu\n", drive[his]["body"].text
  end

  test "says that there is none to add when there is none" do
    older
    assert_empty shown["lacking"]
    ask_for_rows
    assert_match "Não falta nenhuma linha", response.body
  end

  test "a place that is not where Brain wrote it, and a look that leaves out what it was asked, keep it from being written" do
    older "evolucao"
    moved = lambda { |document, asked| document.tap { document[:docs]&.each { |one| one[:marked]&.each { |mark| mark[:start] += 1 if mark[:name] == "brain:ganho" } } } }
    self.bends = moved
    add
    assert_match "a tabela não tem o tamanho que ele deixou", outcome
    self.bends = nil
    sync

    %i[ suggested struck unplaced resumo ].each { |key| refuses_a_look { |one| one.delete(key) } }
    %i[ start row table table_end ].each { |key| refuses_a_look { |one| one[:marked].each { it.delete(key) } } }
    refuses_a_look { |one| one[:revision] = nil }
    assert_not_includes page_turns, :sync
  end

  test "an empty line above the table, and a comment or a suggestion in the Detalhamento, do not matter; what he types between the look and the writing does" do
    older "evolucao"
    body.type "\n"
    drive[doc]["comments"] = 2
    body.suggested << "uma ideia dele"
    add
    assert_equal "concluido", sends.last.status, outcome

    drive.delete doc
    older "evolucao"
    looked = false
    self.bends = ->(document, asked) { document.tap { body.type_at_end("MEU") unless looked || asked["requests"] ; looked = true } }
    add
    self.bends = nil
    assert_equal "falhou", sends.last.status
    assert_match(/\AO agente viu que o documento mudou e não mexeu nele\. O documento não ficou como você aprovou/, outcome)
    assert_not_includes body.ranges, "brain:evolucao"
  end

  test "a table that is longer or shorter than what Brain wrote, which its words do not tell, takes no row, and one that is as it was again does" do
    { -> { body.type_in "brain:relacionado", "       " } => -> { 7.times { body.take_from "brain:relacionado", " " } }, -> { body.type_in "brain:relacionado", "  " } => -> { 2.times { body.take_from "brain:relacionado", " " } },
      -> { body.take_from "brain:relacionado", " " } => -> { body.type_in "brain:relacionado", " " }, -> { body.type_in "brain:relacionado", "\n" } => -> { body.take_from "brain:relacionado", "\n" },
      -> { body.picture_in "brain:relacionado" } => -> { body.take_picture_from "brain:relacionado" }, -> { body.type_in "brain:problema", " " } => -> { body.take_from "brain:problema", " " } }.each_with_index do |(his, back), at|
      older "evolucao", "arquivos"
      his.call
      left = body.text
      add
      assert_equal [ "falhou", left, false ], [ sends.last.status, body.text, page_turns.include?(:sync) ], at
      assert_match "a tabela não tem o tamanho que ele deixou", outcome
      assert_match "conserte isso no documento e confira o Resumo de novo", shown["barred"]

      back.call
      sync
      add
      assert_equal "concluido", sends.last.status, outcome
      assert_equal [ "Relacionado", "Arquivos relacionados" ], body.bold.last(2)
      drive.delete doc
    end
  end

  test "goes only as he read it: a row whose text changed in Brain since his yes, or while the agent looked, does not" do
    older "evolucao"
    ask_for_rows
    accept run: false
    change_status "priorizada"
    sends.last.execute_now
    assert_match "O que você aprovou mudou", outcome

    looked = false
    self.bends = ->(document, _) { document.tap { change_status("piloto") unless looked ; looked = true } }
    add
    self.bends = nil
    assert_match "O que você aprovou mudou", outcome
    assert_not_includes page_turns, :sync
  end

  test "the text of a new row is not bold, whatever the row above it is" do
    older "arquivos"
    body.embolden_row "brain:relacionado"
    add
    assert_equal "concluido", sends.last.status, outcome
    assert_equal [ true, false ], %w[ relacionado arquivos ].map { body.bold_in?("brain:#{it}") }
  end

  test "a send cut in the middle writes once at most, and one taken up again says what it found" do
    older "evolucao"
    self.cuts = [ :sync, :before ]
    add
    assert_match "não achou no documento as linhas novas", outcome
    self.cuts = nil
    acting_as(:owner) { sends.last.retry }
    sends.last.execute_now
    assert_match(/\ANuma conferida de antes.*aprove de novo/, outcome)
    assert_equal [ 1, false ], [ page_turns.count(:sync), body.ranges.include?("brain:evolucao") ]

    self.cuts = [ :sync, :after ]
    add
    assert_equal [ "concluido", 1 ], [ sends.last.status, body.ranges.count("brain:evolucao") ], outcome
  end

  test "a writing nobody saw is settled by a look with a yes of its own, and nothing else is written until then" do
    older "evolucao"
    unseen
    assert_match "não conseguiu conferir se elas entraram", outcome
    assert_match "não sabe se o Resumo mudou", shown["barred"]
    ask_for_rows
    assert_match "não sabe se o Resumo mudou", response.body
    { "page_remove" => {}, "page_suggest" => { detail: "Outra ideia." } }.each { |act, more| ask(act, **more) and assert_match("Confira o Resumo antes", response.body, act) }

    # Another he linked is the one-pager now: this one is only looked at.
    acting_as(:owner) { DocLink.link(target: CODE, ref: "https://docs.google.com/document/d/documento-do-dono-demo/edit", kind: "one-pager") }
    assert_equal [ [], nil, nil ], shown.values_at("lacking", "add_rows", "barred")
    turns.clear
    ask "page_sync"
    assert_select "[data-document-notes], [data-gate-payload]", /sem escrever nada/
    accept
    assert_equal [ [ :look_rows ], "concluido" ], [ page_turns, sends.last.status ]
    assert_match "as linhas novas estão no documento", outcome
    assert_equal "door_setting_page_sync_asked", Event.where("action LIKE 'door_setting_page%'").order(:id).last.action, "it was only a look"
    assert_empty shown["lacking"]
    assert_equal 1, body.ranges.count("brain:evolucao")
  end

  test "a suggestion nobody saw is looked at first" do
    older "evolucao"
    unseen { ask("page_suggest", detail: "Reservar o forno às sextas.") && accept }
    assert_match "Confira as sugestões antes", shown["barred"]
    ask_for_rows
    assert_match "Confira as sugestões antes", response.body
    ask "page_suggest", detail: ""
    accept
    assert_nil shown["barred"]
    add
    assert_equal "concluido", sends.last.status, outcome
  end

  test "a look that finds that the rows nobody saw did not go in says so, and did what he asked" do
    older "evolucao"
    unseen { instead { nil } }
    assert_match "não conseguiu conferir se elas entraram", outcome
    sync
    assert_equal "concluido", sends.last.status
    assert_match "não achou no documento as linhas novas", outcome
    add
    assert_equal [ "concluido", 1 ], [ sends.last.status, body.ranges.count("brain:evolucao") ], outcome
  end

  test "a look that could not read a new row settles nothing" do
    older "evolucao"
    self.bends = ->(document, _) { document.tap { document[:docs]&.each { |one| one[:marked]&.each { |mark| mark[:text] = nil if mark[:name] == "brain:evolucao" } } } }
    add
    self.bends = nil
    assert_match "não conseguiu conferir se elas entraram", outcome
    sync
    assert_equal "concluido", sends.last.status, outcome
    assert_match "como você aprovou: Evolução da solução", outcome
  end

  test "a mark with no row is no row, and not the document of before" do
    older "evolucao"
    instead { body.apply [ { "createNamedRange" => { "name" => "brain:evolucao", "range" => { "startIndex" => 1, "endIndex" => 3 } } } ] }
    assert_equal "falhou", sends.last.status
    assert_match "não ficou como você aprovou", outcome
    assert_equal [ "Evolução da solução" ], shown["lacking"]
  end

  test "the send nobody saw, taken up again, only looks" do
    older "evolucao"
    unseen
    his { revise(problem: "outro") }
    turns.clear
    acting_as(:owner) { sends.last.retry }
    sends.last.execute_now
    assert_equal [ [ :look_rows ], "concluido" ], [ page_turns, sends.last.status ], outcome
  end

  test "an agent that does more than he approved, or less, is caught, whatever it says" do
    { ->(_) { body.type_at_end "E mais isto." } => /não ficou como você aprovou/, ->(_) { body.type_in "brain:problema", "MAIS " } => /não ficou como você aprovou/,
      ->(_) { body.suggested << "uma ideia do agente" } => /As sugestões que há no documento não são as de antes/, ->(asked) { body.apply [ { "insertTableRow" => asked["requests"].first["insertTableRow"] } ] } => /fora do lugar/,
      ->(_) { body.unname "brain:evolucao" } => /a marca do Brain falta em alguma/,
      ->(_) { body.displace "brain:evolucao" } => /a marca do Brain falta em alguma|não ficou como você aprovou/ }.each do |more, said|
      older "evolucao"
      did = false
      self.bends = ->(document, asked) { document.tap { more.call(asked) && did = true if asked["requests"] && !did } }
      add
      self.bends = nil
      assert_equal "falhou", sends.last.status, said
      assert_match said, outcome
      drive.delete doc
    end
  end

  test "goes in no other voice: an agent alone, a run with nobody there and a round add nothing" do
    older "evolucao"
    seen, left = shown["add_rows"], body.text
    assert_includes seen["does"], "Abaixo de: Sugestão"
    assert_equal %w[ gate_required forbidden_presence ], [ :agent, :unattended ].map { call_as(it).dig("error", "code") }
    assert_equal "gate_required", call_as(:agent, digest: seen["digest"], quote: "pode ser").dig("error", "code")
    assert_match "Mostre ao dono", call_as(:agent, digest: shown["sync"]["digest"], quote: "aprovo").dig("error", "message")
    assert_equal "forbidden_presence", call_as(:unattended, digest: seen["digest"], quote: "aprovo").dig("error", "code")
    round
    assert_empty page_turns
    assert_equal left, body.text

    Run.find(call_as(:agent, digest: seen["digest"], quote: "aprovo").dig("data", "run")).execute_now
    assert_includes body.ranges, "brain:evolucao"
  end

  test "a row that does not fit in one request is refused before his yes, and no text of the document is kept" do
    older "problema"
    his { revise(problem: "a" * 30_000) }
    ask_for_rows
    assert_match "não cabe num pedido só", response.body
    assert_empty page_turns

    his { revise(problem: "curto") }
    body.type_at_end "segredo-do-forno"
    add
    assert_no_match(/segredo-do-forno/, Doors::Attempt.all.map { it.attributes.to_json }.join + outcome)
  end

  test "says what the cards lack in as many queries however many one-pagers lack a row" do
    list = lambda do
      get "/portfolio/pastas"
      queries_in { get "/portfolio/pastas" }
    end
    codes = [ CODE, *Array.new(2) { |at| "OPP-#{9001 + at}" } ]
    codes.drop(1).each { |code| Opportunities::Opportunity.find_by!(code: CODE).dup.update!(code:, title: "Outra #{code.last}") }
    codes.each { |code| ask("make", code:) and accept("folder_send") }
    make = ->(code) { without_the_rows("evolucao") { ask("page_make", code:, detail: DETAIL) and accept } }
    make.call CODE
    before = list.call
    codes.drop(1).each(&make)
    assert_equal before, list.call
    assert_select "[data-one-pager-lacking]", 3
    assert_select "[data-command=drive-page-add-rows]", 3
  end

  private
    DETAIL = "Um caderno no balcão."

    def his(&) = acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).instance_eval(&) }
    def change_status(status) = his { change_status(status) }
    def folder = drive.keys.find { drive[it]["name"].start_with?(CODE) }
    def doc = docs.keys.sole
    def body = docs.values.sole["body"]
    def row(key) = body.in_range("brain:#{key}")
    def squeezed(text) = text.gsub(/\s/, "")
    def sends = Run.where(kind: "page_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def shown = OpportunityDrive::ShowFolders.call("code" => CODE)["folders"].sole["one_pager"]

    # One made by a Brain that did not have these rows.
    def older(*rows)
      unless drive.values.any? { it["name"].start_with?(CODE) }
        ask "make"
        accept "folder_send"
      end
      without_the_rows(*rows) { ask("page_make", detail: DETAIL) and accept }
      assert_equal "concluido", sends.last.status, outcome
      turns.clear
    end

    def ask(act, code: CODE, **more)
      get dev_session_path
      post "/opportunity_drive/#{@act = act}", params: (@asked = { code:, **more }).dup, headers: PAGE
    end

    def accept(kind = "page_send", run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] }), headers: PAGE
      assert_response :see_other, css_select("[role=alert], [role=status], dialog").text.squish.first(600)
      Run.where(kind:).last.execute_now if run
    end

    def ask_for_rows = ask("page_add_rows")
    def add = ask_for_rows && accept
    def sync = ask("page_sync") && accept

    # The agent says that it wrote the rows, and what it did is in the block, on the document of before.
    def instead
      left, before = Marshal.load(Marshal.dump(body)), bends
      self.bends = lambda do |document, asked|
        if asked["requests"]
          drive[doc]["body"] = left
          yield
        end
        before ? before.call(document, asked) : document
      end
      add
      self.bends = before
    end

    # The writing goes in, and the look after it fails.
    def unseen
      wrote = false
      self.bends = ->(document, asked) { wrote && !asked["requests"] ? { status: "falhou" } : document.tap { wrote = true if asked["requests"] } }
      block_given? ? yield : add
      self.bends = nil
    end

    def refuses_a_look
      self.bends = ->(document, _) { document.tap { yield document[:docs].sole } }
      add
      assert_equal "falhou", sends.last.status
      self.bends = nil
      assert_not_includes body.ranges, "brain:evolucao"
    end

    def call_as(presence, **params)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/page_add_rows.json", params: { code: CODE, **params }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
