require "test_helper"

# The Resumo of a one-pager that is on his Drive, kept in step with Brain (P6-06d, J-05, spec/06 §7): each time with his yes to the lines that change,
# and only in what Brain marked, wrote and nobody touched since. The agent, the Drive and its Docs are fake.
class OpportunityOnePagersSyncTest < ActionDispatch::IntegrationTest
  include FakeOnePagers, QueryCounting

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE = "OPP-0091"
  DETAIL = "## Proposta\nUm caderno de encomendas 🥐 no balcão.".freeze

  setup :let_agents_bring_all

  setup do
    open_the_drive
    ask "make"
    accept "folder_send"
    ask "page_make", detail: DETAIL
    accept
    assert_equal "O seu agente diz que o one-pager está lá, com o texto que você aprovou.", outcome
    turns.clear
  end

  test "rewrites with his yes the lines that changed in Brain, which he reads before and after, and no other" do
    change problem: "os pedidos se perdem", title: "Encomendas de Natal pelo caderno"
    ask "page_sync"
    assert_response :unprocessable_content
    assert_empty turns
    lines = css_select("[data-gate-payload] li").map(&:text)
    assert_equal [ "Título", "Antes: OPP-0091: Encomendas de Natal por mensagem", "Depois: OPP-0091: Encomendas de Natal pelo caderno", "",
      "Problema", "Antes: #{PROBLEM}", "Depois: os pedidos se perdem" ], lines
    assert_select "[data-document-notes]", /só dentro das linhas do Resumo que ele marcou/

    accept
    assert_equal [ :look_rows, :sync, :look_rows ], page_turns
    assert_equal [ "brain:titulo", "brain:problema" ], turns.find { it[:turn] == :sync }[:asked]["requests"].map { it.dig("replaceNamedRangeContent", "namedRangeName") }
    assert_equal [ "OPP-0091: Encomendas de Natal pelo caderno", "os pedidos se perdem", "Atendimento" ], %w[ titulo problema area ].map { body.in_range("brain:#{it}") }
    assert_match "Um caderno de encomendas 🥐 no balcão.", body.text
    assert_equal "O seu agente diz que o Resumo está como você aprovou.", outcome
    assert_equal "door_setting_page_sync_asked", Event.where("action LIKE 'door_setting_page%'").order(:id).last.action

    # What is there now is Brain's again: nothing to change, and Desfazer takes it.
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-command=drive-page-sync]", "Conferir o Resumo"
    ask "page_remove"
    accept
    assert_empty docs
  end

  test "a line somebody edited, moved, unmarked or commented on is his: nothing is written, and the page says why" do
    id = docs.keys.sole
    { -> { body.type_in "brain:problema", "MEU " } => "o texto mudou", -> { body.displace "brain:problema" } => "está fora do lugar", -> { body.unname "brain:problema" } => "a marca do Brain saiu",
      -> { drive[id]["marks"] = { "brain:problema" => { comments: 1 } } } => "tem comentário ou sugestão", -> { drive[id]["marks"] = { "brain:problema" => { suggestions: true } } } => "tem comentário ou sugestão" }.each do |his, why|
      was = Marshal.load(Marshal.dump(drive[id]))
      his.call
      left = body.text
      change problem: "os pedidos se perdem", suggestion: "um caderno"
      sync
      assert_equal [ "falhou", left ], [ sends.last.status, body.text ], why
      assert_match "Problema (#{why}", outcome
      assert_not_includes page_turns, :sync, why

      get "/portfolio/pastas/#{CODE}"
      assert_select "[data-one-pager-apart] li", /Problema.*#{why}.*os pedidos se perdem/m
      # The others go with his next yes, which leaves that one alone.
      sync
      assert_equal "concluido", sends.last.status, outcome
      assert_equal "um caderno", body.in_range("brain:sugestao")
      assert_no_match "os pedidos se perdem", body.text
      assert_match "Problema (#{why}", outcome

      drive[id] = was
      change problem: PROBLEM, suggestion: nil
      sync
      turns.clear
      sync
      assert_equal "concluido", sends.last.status, outcome
      turns.clear
    end
  end

  test "a line of his is Brain's again once the two agree, whichever of them changed" do
    change problem: "os pedidos se perdem"
    body.type_in "brain:problema", "MEU "
    sync
    assert_equal %w[ problema ], shown["apart"].pluck("row")

    change problem: body.in_range("brain:problema")
    sync
    assert_equal [ "concluido", [] ], [ sends.last.status, shown["apart"] ]
    assert_not_includes page_turns, :sync, "there was nothing to write"

    change problem: "de novo outro"
    sync
    assert_equal "de novo outro", body.in_range("brain:problema")
  end

  test "an edit in a line that did not change in Brain is found by the look, kept, and asked about" do
    body.type_in "brain:area", "MEU "
    ask "page_sync"
    assert_select "[data-gate-payload] li", /sem escrever nada/
    accept
    assert_equal [ [ :look_rows ], "concluido" ], [ page_turns, sends.last.status ]
    assert_match "Área (o texto mudou", outcome
    assert_equal %w[ area ], shown["apart"].pluck("row")
  end

  test "what is in the Detalhamento, and a comment there, is not the Resumo's to stop, and stays" do
    body.type_at_end "Minha linha."
    drive[docs.keys.sole]["comments"] = 2
    change problem: "os pedidos se perdem"
    sync
    assert_equal [ "concluido", "os pedidos se perdem" ], [ sends.last.status, body.in_range("brain:problema") ]
    assert_match "Minha linha.", body.text
  end

  test "a comment whose place nobody could tell stops it, and makes no line his" do
    drive[docs.keys.sole]["unplaced"] = 1
    change problem: "os pedidos se perdem"
    sync
    assert_equal [ "falhou", PROBLEM, [] ], [ sends.last.status, body.in_range("brain:problema"), shown["apart"] ]
    assert_match "não conseguiu lê-la", outcome
  end

  test "what he types between the look and the writing keeps it from being written" do
    change problem: "os pedidos se perdem"
    looked = false
    self.bends = lambda do |document, asked|
      body.type_in("brain:problema", "MEU ") unless looked || asked["requests"]
      looked = true
      document
    end
    sync
    assert_equal "falhou", sends.last.status
    assert_match "MEU", body.in_range("brain:problema")
  end

  test "a writing nobody confirmed is said to be one of two, and is settled by the next look, with no second one under that yes" do
    change problem: "os pedidos se perdem"
    wrote = false
    self.bends = ->(document, asked) { wrote && !asked["requests"] ? { status: "falhou" } : document.tap { wrote = true if asked["requests"] } }
    sync
    self.bends = nil
    assert_match "não conseguiu conferir se o Resumo mudou", outcome

    ask "page_remove"
    assert_match "Confira o Resumo antes", response.body
    change problem: "ainda outro"
    ask "page_sync"
    assert_includes css_select("[data-gate-payload] li").map(&:text), "Antes: #{PROBLEM}, ou: os pedidos se perdem (o Brain não sabe qual dos dois está lá)"
    accept
    assert_equal [ "concluido", "ainda outro" ], [ sends.last.status, body.in_range("brain:problema") ]
  end

  test "a line he brought to Brain's text by hand is not written again, so what he commented on it stays" do
    change problem: "os pedidos se perdem", suggestion: "um caderno"
    body.apply [ { "replaceNamedRangeContent" => { "namedRangeName" => "brain:problema", "text" => "os pedidos se perdem" } } ]
    comment_on "problema"
    sync
    assert_equal [ "concluido", [ "brain:sugestao" ] ], [ sends.last.status, sent_lines ], outcome
    assert_equal "um caderno", body.in_range("brain:sugestao")
  end

  test "what he commented on after a writing nobody confirmed stays, whatever his next yes brings" do
    change problem: "os pedidos se perdem"
    write_unseen
    comment_on "problema"
    change suggestion: "um caderno"
    sync
    assert_equal [ "concluido", [ "brain:sugestao" ] ], [ sends.last.status, sent_lines ], outcome

    change problem: "ainda outro", suggestion: "dois cadernos"
    sync
    assert_equal [ "falhou", "os pedidos se perdem" ], [ sends.last.status, body.in_range("brain:problema") ]
    assert_match "Problema (tem comentário ou sugestão)", outcome
    assert_equal 2, page_turns.count(:sync)
  end

  test "after half a writing, says which lines went in and which did not" do
    change problem: "os pedidos se perdem", suggestion: "um caderno"
    self.bends = lambda do |document, asked|
      body.apply([ { "replaceNamedRangeContent" => { "namedRangeName" => "brain:sugestao", "text" => "não consta" } } ]) if asked["requests"]
      document
    end
    sync
    assert_equal "falhou", sends.last.status
    assert_match "Estas linhas estão como você aprovou: Problema.", outcome
    assert_match "Estas continuam como antes: Sugestão", outcome
    assert_no_match(/não mudou|não atualizou|não escreveu/, outcome)
  end

  test "never denies a writing that may have gone in, once he edited a line since" do
    change problem: "os pedidos se perdem", suggestion: "um caderno"
    write_unseen
    body.type_in "brain:problema", "MEU "
    acting_as(:owner) { sends.last.retry }
    sends.last.execute_now
    assert_equal [ "falhou", 1 ], [ sends.last.status, page_turns.count(:sync) ]
    assert_match "Problema (o texto mudou", outcome
    assert_match "Estas linhas estão como você aprovou: Sugestão.", outcome
    assert_no_match(/não escreveu|não mexeu|não mudou/, outcome)
  end

  test "a line whose mark is gone has a way out of its own, and no question that leads nowhere" do
    body.unname "brain:problema"
    change problem: "os pedidos se perdem"
    sync
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager-apart]", /O Brain não atualiza mais esta linha/
    assert_select "[data-one-pager-apart]", /lixeira do Drive e use Conferir e repor/
    assert_select "[data-one-pager-apart]", text: /Qual vale\?|volta a ser atualizada/, count: 0
  end

  test "a second mark of the same name in another tab keeps the line from being written" do
    drive[docs.keys.sole]["other_tab"] = %w[ brain:problema ]
    change problem: "os pedidos se perdem"
    sync
    assert_match "Problema (está fora do lugar", outcome
    assert_not_includes page_turns, :sync
  end

  test "names the lines nobody could read, and says that it checked nothing when it read none" do
    drive[docs.keys.sole]["marks"] = { "brain:area" => { comments: nil } }
    sync
    assert_equal "concluido", sends.last.status
    assert_match "Ninguém conseguiu conferir estas linhas: Área (", outcome

    drive[docs.keys.sole]["marks"] = body.ranges.index_with { { comments: nil } }
    sync
    assert_equal "falhou", sends.last.status
    assert_match "Ninguém conseguiu conferir estas linhas: Título (", outcome
    assert_no_match "conferiu o Resumo", outcome
  end

  test "after a writing nobody confirmed, one he links keeps the check, which only looks, and the Desfazer it leads to" do
    change problem: "os pedidos se perdem"
    write_unseen
    link_another
    change problem: "ainda outro"
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-command=drive-page-sync]", "Conferir o Resumo"
    turns.clear
    sync
    assert_equal [ "concluido", [ :look_rows ], "os pedidos se perdem" ], [ sends.last.status, page_turns, body.in_range("brain:problema") ]

    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-command=drive-page-sync]", 0
    ask "page_remove"
    accept
    assert_empty docs
  end

  test "is not offered, and is refused, while another he linked is the one-pager" do
    link_another
    change problem: "os pedidos se perdem"
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-one-pager=linked]"
    assert_select "[data-command=drive-page-sync], [data-one-pager-changes]", 0
    ask "page_sync"
    assert_match "O Brain só atualiza o one-pager que ele mesmo criou", response.body
  end

  test "writes nothing when nobody said in which revision the Doc is" do
    change problem: "os pedidos se perdem"
    self.bends = ->(document, _asked) { document.tap { it[:docs]&.each { |doc| doc[:revision] = nil } } }
    sync
    assert_equal [ "falhou", [ :look_rows ], PROBLEM ], [ sends.last.status, page_turns, body.in_range("brain:problema") ]
    assert_match "não disse em que revisão", outcome
  end

  test "asks again whether his yes stands between the look and the writing" do
    change problem: "os pedidos se perdem"
    self.bends = ->(document, _asked) { document.tap { change problem: "outro" } }
    sync
    assert_equal [ "falhou", [ :look_rows ], PROBLEM ], [ sends.last.status, page_turns, body.in_range("brain:problema") ]
    assert_match "O que você aprovou mudou", outcome
  end

  test "says at the gate that this writing has no Desfazer, and that Google may not keep the text of before" do
    change problem: "os pedidos se perdem"
    ask "page_sync"
    assert_select "[data-document-notes]", /não tem Desfazer/
    assert_select "[data-document-notes]", /pode juntar/
  end

  test "each line that is his says what he can do, and asks only what he can answer" do
    body.type_in "brain:problema", "MEU "
    body.type_in "brain:prioridade", "9"
    body.displace "brain:sugestao"
    comment_on "tipo"
    change kind: "melhoria-de-processo"
    sync
    ways = shown["apart"].to_h { [ it["row"], it["way"] ] }
    assert_match "Qual vale?", ways["problema"]
    assert_match "monta esta linha com os campos da oportunidade", ways["prioridade"]
    assert_match "o nome que o Brain deu", ways["sugestao"]
    assert_match "aceite ou recuse a sugestão", ways["tipo"]
    assert_equal 1, ways.values.count { it.include?("Qual vale?") }
    get "/portfolio/pastas/#{CODE}"
    ways.each_value { |way| assert_select "[data-one-pager-apart]", /#{Regexp.escape(way)}/ }
  end

  test "reads what the cards say of their one-pagers in as many queries however many cards and one-pagers there are" do
    make_folder = lambda do |code|
      ask "make", code: code
      accept "folder_send"
    end
    # Each says all there is to look up: a process, and the code of another record.
    make_page = lambda do |code|
      ask "page_make", detail: DETAIL, code: code
      accept
      ask "page_suggest", detail: "Junta com OPP-0092.", code: code
      accept
      Opportunities::Opportunity.find_by!(code:).update_columns(problem: "mais um, por causa de OPP-0092")
    end
    cards = -> { queries_in { OpportunityDrive::Entry.all.each { |entry| entry.one_pager.then { [ it.linked, it.syncing.changes, it.apart, it.looking? ] } } } }
    list = lambda do
      get "/portfolio/pastas"
      queries_in { get "/portfolio/pastas" }
    end

    change problem: "outro, por causa de OPP-0092"
    make_folder.call "OPP-0092"
    make_page.call "OPP-0092"
    two = cards.call

    # The folders of the others are there from here on: only the one-pagers grow.
    others = Array.new(2) { |at| another("OPP-#{9001 + at}") }.each(&make_folder)
    before = list.call
    others.each(&make_page)
    assert_equal [ two, before ], [ cards.call, list.call ]
    assert_select "[data-one-pager-changes]", 4
  end

  test "a send cut before or after the writing writes once at most" do
    change problem: "os pedidos se perdem"
    self.cuts = [ :sync, :before ]
    sync
    assert_match "o Resumo não mudou", outcome
    self.cuts = nil
    acting_as(:owner) { sends.last.retry }
    sends.last.execute_now
    assert_equal [ 1, PROBLEM ], [ page_turns.count(:sync), body.in_range("brain:problema") ]

    self.cuts = [ :sync, :after ]
    sync
    assert_equal [ "concluido", "os pedidos se perdem" ], [ sends.last.status, body.in_range("brain:problema") ]
  end

  test "stops when Brain changed after his yes, and when another Doc took its place" do
    change problem: "os pedidos se perdem"
    ask "page_sync"
    accept run: false
    change problem: "outro"
    sends.last.execute_now
    assert_match "O que você aprovou mudou", outcome

    id = docs.keys.sole
    put_doc "One-pager — OPP-0091: meu", parent: folder, text: "Meu"
    ask "page_sync"
    accept
    assert_match "mais de um one-pager", outcome
    drive.delete(drive.keys.last)
    ask "page_make", detail: DETAIL
    accept

    { -> { drive[id]["name"] = "Meu documento" } => "está em outro lugar, ou com outro nome", -> { drive[id]["trashed"] = true } => "não está mais na pasta" }.each do |his, said|
      was = drive[id].dup
      his.call
      sync
      assert_match said, outcome
      drive[id] = was
      ask "page_make", detail: DETAIL
      accept
    end
    assert_not_includes page_turns, :sync
  end

  test "writes in no other one-pager that took the place of Brain's, nor in Brain's in the trash" do
    change problem: "os pedidos se perdem"
    id, his = docs.keys.sole, put_doc("One-pager — OPP-0091: meu", parent: folder, text: "Meu")
    drive[id]["trashed"] = true
    sync
    assert_match "agora é outro", outcome
    assert_not_includes page_turns, :sync
    assert_equal [ PROBLEM, "Meu\n" ], [ drive[id]["body"].in_range("brain:problema"), drive[his]["body"].text ]
  end

  test "is offered for the one Brain made and wrote alone" do
    drive[docs.keys.sole]["trashed"] = true
    his = put_doc "One-pager — OPP-0091: meu", parent: folder, text: "Meu"
    ask "page_make", detail: DETAIL
    accept
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-command=drive-page-sync]", 0
    ask "page_sync"
    assert_match "O Brain só atualiza o one-pager que ele mesmo criou", response.body
    assert_equal "Meu\n", drive[his]["body"].text
  end

  test "goes for an opportunity that ended, whose stage is what changed" do
    Opportunities::Opportunity.find_by!(code: CODE).update_columns(status: "entregue")
    sync
    assert_equal [ "concluido", "Entregue" ], [ sends.last.status, body.in_range("brain:status") ]
  end

  test "takes a relay with his words and the digest of what he saw, and nobody alone" do
    change problem: "os pedidos se perdem"
    seen = shown["sync"]
    assert_includes seen["does"], "Depois: os pedidos se perdem"
    assert_equal "gate_required", call_as(:agent, digest: seen["digest"], quote: "pode ser").dig("error", "code")
    assert_match "Mostre ao dono", call_as(:agent, digest: "0" * 64, quote: "aprovo").dig("error", "message")
    assert_equal "forbidden_presence", call_as(:unattended, digest: seen["digest"]).dig("error", "code")
    assert_equal 1, sends.count

    Run.find(call_as(:agent, digest: seen["digest"], quote: "aprovo").dig("data", "run")).execute_now
    assert_equal "os pedidos se perdem", body.in_range("brain:problema")
  end

  test "what does not fit in one request is refused before his yes" do
    change problem: "a" * 30_000
    ask "page_sync"
    assert_match "não cabe num pedido só", response.body
    assert_empty turns
  end

  test "keeps no text of what is in the Doc" do
    body.type_in "brain:problema", "segredo-do-forno "
    change problem: "os pedidos se perdem"
    sync
    assert_no_match(/segredo-do-forno/, Doors::Attempt.all.map { it.attributes.to_json }.join + sends.last.steps.sole.message)
  end

  private
    PROBLEM = "as encomendas de Natal chegam por telefone e se perdem no caderno do balcão"

    def folder = drive.keys.find { drive[it]["name"].start_with?("OPP-0091") }
    def body = docs.values.sole["body"]
    def sends = Run.where(kind: "page_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def shown = OpportunityDrive::ShowFolders.call("code" => CODE)["folders"].sole["one_pager"]
    def change(**columns) = Opportunities::Opportunity.find_by!(code: CODE).update_columns(columns)

    def ask(act, detail: nil, code: CODE)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code:, detail: }.compact).dup, headers: PAGE
      @act = act
    end

    def accept(kind = "page_send", run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).last.execute_now if run
    end

    def sync
      ask "page_sync"
      accept
    end

    # The lines the last writing was handed.
    def sent_lines = turns.select { it[:turn] == :sync }.last.to_h.dig(:asked, "requests").to_a.map { it.dig("replaceNamedRangeContent", "namedRangeName") }
    def comment_on(key) = drive[docs.keys.sole]["marks"] = { "brain:#{key}" => { comments: 1, suggestions: true } }

    def link_another = acting_as(:owner) { DocLink.link(target: CODE, ref: "https://docs.google.com/document/d/documento-do-dono-demo/edit", kind: "one-pager") }
    # One more, like it.
    def another(code) = code.tap { Opportunities::Opportunity.find_by!(code: CODE).dup.tap { |copy| copy.update!(code:, title: "Outra #{code.last}") } }

    # The writing goes in, and the look after it fails.
    def write_unseen
      wrote = false
      self.bends = ->(document, asked) { wrote && !asked["requests"] ? { status: "falhou" } : document.tap { wrote = true if asked["requests"] } }
      sync
      self.bends = nil
    end

    def call_as(presence, **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/page_sync.json", params: { code: CODE, **body }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
