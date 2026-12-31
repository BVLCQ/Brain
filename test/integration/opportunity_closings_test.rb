require "test_helper"

# The closing of an opportunity's folder on his Drive (P6-06f, J-08, spec/06 §7): [Done] before the name of a delivered one and of its one-pager's, the trash for a dropped
# one, with what he read that is inside, each with his yes to that one, and back again. The agent and the Drive are fake.
class OpportunityClosingsTest < ActionDispatch::IntegrationTest
  include FakeCopies

  setup :let_agents_bring_all

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE, PAPER = "OPP-0091", "SRC-0902"
  NAME = "OPP-0091: Encomendas de Natal por mensagem"
  READS = %w[ get_file_metadata search_files ].freeze

  setup do
    open_the_drive
    ask "make"
    accept
    @folder = folders.keys.sole
  end

  test "a delivered one gets the mark before its name and its one-pager's, with one yes, and loses it with another" do
    with_one_pager
    ends "entregue"
    turns.clear
    ask "close"
    assert_response :unprocessable_content
    assert_match "na frente do nome da pasta de OPP-0091", response.body
    assert_match "na frente do nome do one-pager de OPP-0091", response.body
    assert_empty turns

    accept
    assert_equal [ "[Done] #{NAME}", "[Done] #{@page_name}" ], [ drive[@folder]["name"], drive[page]["name"] ]
    assert_equal [ READS, [ *READS, "update_file" ], READS ], turns.map { it[:allowed].sort }
    assert_match "A pasta desta oportunidade está com “[Done]” no nome", outcome
    assert_equal [ true, true, nil ], closing.values_at("done", "confirmed", "close")
    assert_nil shown["remove"]
    assert_nil shown.dig("one_pager", "remove")

    ask "remove"
    assert_match "use antes Desfazer o fechamento", response.body
    ask "page_remove"
    assert_match "use antes Desfazer o fechamento", response.body

    ask "reopen"
    assert_match "Tira o “[Done] ” do nome da pasta", response.body
    accept
    assert_equal [ NAME, @page_name ], [ drive[@folder]["name"], drive[page]["name"] ]
    assert_equal "O “[Done]” saiu do nome.", outcome
    assert closing["close"]
    assert_equal %w[ door_setting_folder_done_asked door_setting_folder_reopen_asked ], asked_events
  end

  test "a dropped one is looked into first, and goes to the trash with a yes to each thing that is inside" do
    with_one_pager
    copy
    mine = put_file("Orçamento do forno.pdf", parent: put("Papéis", parent: @folder))
    ends "descartada"
    turns.clear

    ask "close"
    assert_match "Olha o que há dentro da pasta", response.body
    assert_no_match "Orçamento do forno", response.body
    accept
    assert_equal [ READS ], turns.map { it[:allowed].sort }
    assert_match "O agente achou 5 coisas dentro da pasta", outcome
    assert_not drive[@folder]["trashed"]

    ask "close"
    lines = closing.dig("close", "does").join("\n")
    assert_match(/Vão junto 2 coisas que o Brain não tem registro de ter criado.*Papéis.*Orçamento do forno\.pdf.*Vão junto 3 coisas que o Brain criou.*One-pager/m, lines.then { |it| it })
    assert_match "Orçamento do forno.pdf", response.body
    assert_match "só você a restaura", response.body
    accept
    assert_equal [ true, false, false ], [ @folder, page, mine ].map { drive[it]["trashed"] }, "the folder alone, so that one restore brings it all back"
    assert_equal %w[ get_file_metadata search_files trash_file ], turns[-2][:allowed].sort
    assert_match "A pasta está na lixeira do Drive", outcome
    assert_equal [ (Current.today + 30).iso8601, true, nil ], closing.values_at("in_trash_until", "confirmed", "close")
    assert_equal [ nil, nil ], shown.values_at("one_pager", "sources")
    assert_equal %w[ door_setting_folder_list_asked door_setting_folder_close_asked ], asked_events
  end

  test "what came, left, changed its name or was written in since he read it stops the trash, and he reads the new list" do
    paper = put_file("caderno.txt", parent: @folder)
    ends "descartada"
    look_inside
    { "came" => -> { put_file("carta.txt", parent: @folder) }, "renamed" => -> { drive[paper]["name"] = "caderno velho.txt" }, "written in" => -> { drive[paper]["modified"] = "2026-12-02T10:00:00.000Z" },
      "moved in" => -> { drive[paper]["parent"] = put("Velhos", parent: @folder) }, "left" => -> { drive[paper]["parent"] = "meu-drive-demo" } }.each do |what, change|
      ask "close"
      accept run: false
      change.call
      turns.clear
      sends.last.execute_now
      assert_equal [ "falhou", false, 1 ], [ sends.last.status, drive[@folder]["trashed"], turns.size ], what
      assert_match "mudou desde que você leu", outcome, what
    end
    assert_match "carta.txt", closing.dig("close", "does").join
    assert_no_match "caderno", closing.dig("close", "does").join
    close
    assert drive[@folder]["trashed"]
  end

  test "what changes between Brain's look and the act is for the agent to see" do
    ends "descartada"
    look_inside
    looks = 0
    self.bends = ->(document, asked) { (put_file("carta.txt", parent: @folder) if !asked.key?("act") && (looks += 1) == 1); document }
    close
    assert_equal [ "falhou", false ], [ sends.last.status, drive[@folder]["trashed"] ]
    assert_match "O agente viu que a pasta mudou e não mexeu nela", outcome
  end

  test "a list that says less than it was asked, or that nobody could read whole, is no list" do
    put_file("caderno.txt", parent: @folder)
    ends "descartada"
    { "one left out" => ->(it) { it[:inside] = [] }, "counted short" => ->(it) { it.merge!(found_inside: 0, inside: []) }, "nameless" => ->(it) { it[:inside][0][:name] = nil },
      "of elsewhere" => ->(it) { it[:inside][0][:parent] = "outra-pasta-demo" }, "no day" => ->(it) { it[:inside][0][:modified] = "ontem" }, "unsaid" => ->(it) { it.delete(:inside) } }.each do |what, bend|
      self.bends = ->(document, _) { document.tap(&bend) }
      look_inside
      assert_equal "falhou", sends.last.status, what
      assert_match "não disse tudo o que há dentro", outcome, what
      assert_equal "list", payload_act, what
    end

    self.bends = nil
    50.times { put_file("folha #{it}.txt", parent: @folder) }
    look_inside
    assert_match "mais de 50 coisas", outcome
    assert_equal "list", payload_act
  end

  test "a cut after the trash is told as what nobody confirmed, whoever asks next" do
    ends "descartada"
    look_inside
    self.dies = :after
    close
    assert_match "não confirmou que foi ele quem a tirou", outcome
    assert_equal false, closing["confirmed"]
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-trashed=#{CODE}]", /não confirmou que foi ele/
    assert_no_match "a seu pedido", response.body

    # Taken up again it only looks.
    turns.clear
    taken_up
    assert_equal [ READS ], turns.map { it[:allowed].sort }
  end

  test "a yes whose answer was lost asks for nothing twice" do
    ends "descartada"
    look_inside
    self.dies = :before
    close
    assert_match "A pasta continua no Drive", outcome
    self.dies = nil
    turns.clear
    again
    assert_equal [ "falhou", [ READS ] ], [ sends.last.status, turns.map { it[:allowed].sort } ]
    assert_match "não pede duas vezes com o mesmo sim", outcome
    close
    assert drive[@folder]["trashed"]
  end

  test "a look after that fails leaves it unknown, and the next one says that nobody confirmed it" do
    ends "descartada"
    look_inside
    looks = 0
    self.bends = ->(document, asked) { !asked.key?("act") && (looks += 1) == 2 ? {} : document }
    self.mute = true
    close
    assert_match "não sabe se a pasta foi para a lixeira", outcome
    self.bends = self.mute = nil
    close
    assert_match "não confirmou que foi ele quem a tirou", outcome
    assert_no_match "já não estava lá", outcome
  end

  test "one he put in the trash himself is not said to be Brain's doing" do
    ends "descartada"
    ask "close"
    accept run: false
    drive[@folder]["trashed"] = true
    sends.last.execute_now
    assert_match "já não estava lá", outcome
    assert_nil shown.dig("closing", "in_trash_until")
    get "/portfolio/pastas"
    assert_select "[data-closing=#{CODE}], [data-trashed=#{CODE}]", 0
  end

  test "only he restores it: the button looks whether he did, and Brain knows the folder again" do
    ends "descartada"
    look_inside
    close
    ask "reopen"
    assert_match "sem mudar nada", response.body
    turns.clear
    accept
    assert_match "continua na lixeira", outcome
    assert closing["reopen"]

    drive[@folder]["trashed"] = false
    ask "reopen"
    accept
    assert_equal [ READS, READS ], turns.map { it[:allowed].sort }
    assert_equal [ "there", true, nil ], [ *shown.values_at("state", "made_by_brain"), closing["in_trash_until"] ]
    assert closing["close"], "it waits to be closed again"

    close
    drive.delete(@folder)
    ask "reopen"
    accept
    assert_match "nem na lixeira", outcome
    ask "reopen"
    assert_match "só desfaz o fechamento que ele mesmo pediu", response.body
  end

  test "opened again, it keeps its mark, and with the folder in the trash he is told before another is made" do
    ends "entregue"
    close
    ends "priorizada"
    assert_equal [ true, nil ], closing.values_at("done", "close")
    ask "reopen"
    accept
    assert_equal NAME, drive[@folder]["name"]

    ends "descartada"
    look_inside
    close
    ends "priorizada"
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-folder=#{CODE}] [data-folder-trashed]", /restaure-a no Drive/
    ask "make"
    accept
    assert_equal [ "there", nil ], [ shown["state"], closing["in_trash_until"] ]
    ends "descartada"
    assert_equal "list", payload_act, "what was in the one of before is not what is in this one"
  end

  test "a mark that was there, or that nobody confirmed, is not said to be the agent's, and only Brain's comes off" do
    drive[@folder]["name"] = "[Done] #{NAME}"
    ends "entregue"
    close
    assert_match "já estavam com “[Done]”", outcome
    assert_nil closing["reopen"]
    assert_nil closing["close"]

    drive[@folder]["name"] = NAME
    ends "priorizada"
    ask "make"
    accept
    ends "entregue"
    self.mute = true
    close
    assert_match "não confirmou que foi ele quem o pôs", outcome
    assert_equal [ true, false ], closing.values_at("done", "confirmed")
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-folder-closed]", /não confirmou/
    assert closing["reopen"]
  end

  test "one name changed out of two is said, and the next yes is to the other" do
    with_one_pager
    ends "entregue"
    self.half = 1
    close
    assert_equal "falhou", sends.last.status
    assert_match "Só um dos dois nomes mudou", outcome
    self.half = nil
    assert_equal [ page ], plan.payload["things"]
    close
    assert_equal [ "concluido", "[Done] #{@page_name}" ], [ sends.last.status, drive[page]["name"] ]
  end

  test "an agent that changes more than the mark, or another thing, is not believed" do
    ends "entregue"
    self.bends = ->(document, asked) { (drive[@folder]["name"] = "[Done] OPP-0091: outro nome" if asked["act"] == "done"); document }
    close
    assert_equal "falhou", sends.last.status
    assert_match "mais do que o “[Done]”", outcome

    self.bends = nil
    ask "reopen"
    self.bends = ->(document, asked) { asked["act"] ? document.merge(renamed: [ @folder, ROOT ]) : document }
    accept
    assert_match "outra coisa, além do que você aprovou", sends.last.steps.sole.message + Doors::Attempt.where(kind: "drive_folder").last.message.to_s
  end

  test "a one-pager he took out of the folder is his: nothing changes, and the next yes is to the folder alone" do
    with_one_pager
    ends "entregue"
    ask "close"
    accept run: false
    drive[page]["parent"] = "meu-drive-demo"
    sends.last.execute_now
    assert_match "O one-pager não está mais dentro da pasta", outcome
    assert_equal NAME, drive[@folder]["name"]
    close
    assert_equal [ "[Done] #{NAME}", @page_name ], [ drive[@folder]["name"], drive[page]["name"] ]
  end

  test "a folder he moved, or two of them, stay as they are" do
    ends "entregue"
    { "moved" => -> { drive[@folder]["parent"] = "meu-drive-demo" }, "without its code" => -> { drive[@folder]["name"] = "Natal" }, "two" => -> { put("OPP-0091: cópia") } }.each do |what, change|
      was = drive.deep_dup
      ask "close"
      accept run: false
      change.call
      sends.last.execute_now
      assert_equal "falhou", sends.last.status, what
      assert_empty(drive.values.select { it["name"].start_with?("[Done]") }, what)
      drive.replace(was)
      ends "priorizada"
      ask "make"
      accept
      ends "entregue"
    end
  end

  test "an opportunity that opened again before the agent wrote is not closed" do
    ends "descartada"
    look_inside
    ask "close"
    accept run: false
    ends "priorizada"
    sends.last.execute_now
    assert_equal [ "falhou", false ], [ sends.last.status, drive[@folder]["trashed"] ]
    ask "close"
    assert_match "Esta oportunidade não terminou", response.body

    # Nor one that opened while the agent looked.
    ends "descartada"
    ask "close"
    accept run: false
    self.bends = ->(document, asked) { ends("priorizada") unless asked.key?("act") || OpportunityDrive::Entry.find!(CODE).status == "priorizada"; document }
    turns.clear
    sends.last.execute_now
    assert_equal [ "falhou", false, 1 ], [ sends.last.status, drive[@folder]["trashed"], turns.size ]
  end

  test "of two names, one that had the mark before stays as it was, and one he took the mark off is Brain's no more" do
    with_one_pager
    drive[page]["name"] = "[Done] #{@page_name}"
    ends "entregue"
    close
    assert_match "A pasta desta oportunidade está com “[Done]” no nome", outcome
    assert_equal [ @folder ], OpportunityDrive::Entry.find!(CODE).to_reopen.payload["things"]

    drive[@folder]["name"] = NAME
    ends "priorizada"
    ask "make"
    accept
    assert_nil closing["reopen"]
  end

  test "a folder he restored somewhere else is his" do
    ends "descartada"
    look_inside
    close
    drive[@folder].merge!("trashed" => false, "parent" => "meu-drive-demo")
    ask "reopen"
    accept
    assert_match "ela é sua, e o Brain não mexeu nela", outcome
    assert_equal [ "moved", nil, nil ], [ shown["state"], *closing.values_at("in_trash_until", "close") ]
  end

  test "his words through an agent need the digest he was shown; alone, or with nobody there, nothing is closed" do
    put_file("caderno.txt", parent: @folder)
    ends "descartada"
    look_inside
    was = sends.count
    digest = closing.dig("close", "digest")
    assert_equal "gate_required", call_as(:agent, digest:).dig("error", "code")
    assert_equal "gate_required", call_as(:agent, digest:, quote: "pode ser").dig("error", "code")
    assert_equal "forbidden_presence", call_as(:unattended, digest:).dig("error", "code")
    assert_match "Mostre ao dono", call_as(:agent, digest: "0" * 64, quote: "aprovo").dig("error", "message")
    refused = ->(act) { assert_equal %w[ gate_required forbidden_presence ], %i[ agent unattended ].map { |voice| call_as(voice, act).dig("error", "code") }, act }
    refused.call("later")
    post "/opportunity_drive/later", params: { code: CODE }, headers: PAGE
    refused.call("bring_back")
    assert_equal was, sends.count

    Run.find(call_as(:agent, digest:, quote: "aprovo").dig("data", "run")).execute_now
    assert drive[@folder]["trashed"]
  end

  test "Agora não takes it off the list and off Revisão, until something changes" do
    ends "descartada"
    assert_equal [ CODE ], waiting
    get "/revisao?tipo=pastas"
    assert_select "a[href='/portfolio/pastas/#{CODE}']"

    post "/opportunity_drive/later", params: { code: CODE }, headers: PAGE
    assert_empty waiting
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-closing]", 0
    assert_select "[data-aside=#{CODE}] [data-command=drive-closing-back][aria-keyshortcuts=b]", 1

    post "/opportunity_drive/bring_back", params: { code: CODE }, headers: PAGE
    assert_equal [ CODE ], waiting
    acting_as(:owner) { Event.where(action: "door_setting_closing_brought_back").last.undo }
    assert_empty waiting

    # Dropped once more, it waits once more.
    ends "priorizada"
    ends "descartada"
    assert_equal [ CODE ], waiting

    look_inside
    post "/opportunity_drive/later", params: { code: CODE }, headers: PAGE
    assert_empty waiting
    put_file("carta.txt", parent: @folder)
    close
    assert_equal [ CODE ], waiting, "what is inside is another thing"
    acting_as(:owner) { drive_door.turn_off }
    assert_empty waiting, "nothing could leave"
  end

  test "names whose accents came apart from their letters are one name" do
    title = "Pão de açúcar e canção"
    code = acting_as(:owner) { Opportunities::Opportunity.find_by!(code: "OPP-0092").tap { it.update_columns(title:) }.code }
    self.bends = ->(document, _) { document.deep_dup.tap { |it| [ it[:folder], *it[:folders], *it[:inside], it[:doc] ].grep(Hash).each { |one| one[:name] = one[:name].unicode_normalize(:nfd) } } }
    ask "make", code
    accept
    assert_equal [ "there", true ], shown(code).values_at("state", "made_by_brain")

    id = shown(code)["url"].split("/").last
    put_file("canção.txt", parent: id)
    ends "descartada", code
    2.times do
      ask "close", code
      accept
    end
    assert drive[id]["trashed"]
  end

  test "a folder in the trash is still there for him after a look that was not asked about it" do
    ends "descartada"
    look_inside
    close
    ends "priorizada"
    self.dies = :before
    ask "make"
    accept
    assert_equal "falhou", sends.last.status
    assert closing["in_trash_until"]
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-folder=#{CODE}] [data-folder-trashed]", /restaure-a no Drive/

    self.dies = nil
    ask "reopen"
    accept
    assert_match "continua na lixeira", outcome
    drive[@folder]["trashed"] = false
    ask "make"
    accept
    assert_equal [ "there", true, nil ], [ *shown.values_at("state", "made_by_brain"), closing["in_trash_until"] ], "found by its code, it is back"
  end

  test "a yes is to one ending: after the stage moved and came back, it no longer counts" do
    ends "descartada"
    { "list" => nil, "close" => nil, "done" => "entregue", "reopen" => "entregue" }.each do |act, status|
      ends status if status && OpportunityDrive::Entry.find!(CODE).status != status
      ended = OpportunityDrive::Entry.find!(CODE).status
      ask(act == "reopen" ? "reopen" : "close")
      accept run: false
      assert_equal act, sends.last.arguments["payload"]["act"]
      was = drive.deep_dup
      ends "priorizada"
      sends.last.execute_now
      assert_equal "falhou", sends.last.status, act
      ends ended
      turns.clear
      again
      assert_equal [ "falhou", [], was ], [ sends.last.status, turns, drive ], act
      assert_match "O que você aprovou mudou", outcome, act

      # What the next act needs: the list read, or the mark put.
      act == "reopen" || act == "close" ? next : close
    end
  end

  test "Agora não is to one ending too, whatever is undone after" do
    ends "descartada"
    post "/opportunity_drive/later", params: { code: CODE }, headers: PAGE
    post "/opportunity_drive/bring_back", params: { code: CODE }, headers: PAGE
    ends "priorizada"
    ends "descartada"
    acting_as(:owner) { Event.where(action: "door_setting_closing_brought_back").last.undo }
    assert_equal [ CODE ], waiting
  end

  test "a one-pager that left the folder while the agent worked is said to have left, and not that it was not marked" do
    with_one_pager
    ends "entregue"
    self.bends = ->(document, asked) { (drive[page]["parent"] = "meu-drive-demo") if asked["act"]; document }
    close
    assert_match "O one-pager não está mais dentro da pasta, e o Brain não sabe", outcome
    again
    assert_match "O one-pager não está mais dentro da pasta, e o Brain não sabe", outcome

    drive[@folder]["name"], drive[page]["parent"] = NAME, @folder
    ends "priorizada"
    ask "make"
    accept
    ends "entregue"
    self.bends = ->(document, asked) { (drive[@folder]["parent"] = "meu-drive-demo") if asked["act"]; document }
    close
    assert_match "A pasta saiu do lugar enquanto o agente trabalhava", outcome
  end

  test "a subfolder the agent did not enter is not said to be empty, and an empty one is" do
    shelf = put("Papéis", parent: @folder)
    put("Vazia", parent: shelf)
    ends "descartada"
    look_inside
    assert_match(/a subpasta .*Papéis”$/, does)
    assert_match(/a subpasta .*Vazia.*, dentro de .*Papéis.*, sem nada dentro, pelo que o agente viu/, does)

    put_file("contrato.pdf", parent: shelf)
    left_out = ->(document, _) { document.tap { |it| it[:inside]&.reject! { |one| one[:parent] == shelf } && it[:found_inside] = it[:inside].size } }
    self.bends = left_out
    close
    assert_match "não disse tudo o que há dentro", outcome
    self.bends = ->(document, asked) { left_out.(document, asked).tap { |it| it[:inside]&.each { |one| one[:items] = nil } } }
    close
    assert_match "não disse tudo o que há dentro", outcome
    assert_not drive[@folder]["trashed"]
  end

  test "he reads the folder's own name as it is now, and whether it is Brain's; another name asks him again" do
    ends "descartada"
    look_inside
    assert_match(/Põe na lixeira do Drive a pasta “#{NAME}”/, does)
    assert_match "Foi o Brain que criou esta pasta", does

    ask "close"
    accept run: false
    drive[@folder]["name"] = "OPP-0091: contratos da família"
    sends.last.execute_now
    assert_equal [ "falhou", false ], [ sends.last.status, drive[@folder]["trashed"] ]
    assert_match "mudou desde que você leu", outcome
    assert_match "“OPP-0091: contratos da família”", does

    ends "priorizada"
    drive.delete(@folder)
    put("OPP-0091: minha")
    ask "make"
    accept
    ends "descartada"
    look_inside
    assert_match "“OPP-0091: minha”", does
    assert_match "não tem registro de ter criado esta pasta: ela pode ser sua", does
    assert_no_match "Foi o Brain", does
  end

  test "what is inside the folder he approved is not said of another one that is in its place" do
    ends "descartada"
    ask "close"
    accept run: false
    drive[@folder]["name"] = "Natal"
    put("OPP-0091: outra")
    sends.last.execute_now
    assert_match "outra pasta desta oportunidade no lugar", outcome
    assert_equal "list", payload_act
  end

  private
    def does = closing.dig("close", "does").join("\n")
    def sends = Run.where(kind: "folder_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def page = docs.keys.sole
    def shown(code = CODE) = OpportunityDrive::ShowFolders.call("code" => code)["folders"].sole
    def closing = shown["closing"]
    def plan = OpportunityDrive::Entry.find!(CODE).to_close
    def payload_act = plan.payload["act"]
    def asked_events = Event.where("action LIKE 'door_setting_folder_%_asked'").order(:id).pluck(:action)
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    def waiting = OpportunityDrive::WaitingClosings.call.map(&:code)

    def ends(status, code = CODE)
      acting_as(:owner) { Opportunities::Opportunity.find_by!(code:).change_status(status, reason: "ficou decidido na reunião") }
    end

    def ask(act, code = CODE, **more)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code:, **more }).dup, headers: PAGE
      @act = act
    end

    def accept(kind: "folder_send", run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).order(:id).last.execute_now if run
    end

    def close
      ask "close"
      accept
    end
    alias_method :look_inside, :close

    def with_one_pager
      ask "page_make", detail: "## Proposta\nUm caderno de encomendas no balcão."
      accept kind: "page_send"
      @page_name = drive[page]["name"]
    end

    def copy
      acting_as(:owner) { DocLink.link(target: CODE, ref: PAPER, kind: "fonte") }
      ask "copy_make", original: PAPER
      accept kind: "copy_send"
    end

    def taken_up
      sends.last.tap { |run| run.update_columns(status: "rodando") && run.steps.sole.update_columns(state: "rodando") }
      Run::ExecutionJob.perform_now(sends.last)
    end

    def again(run = sends.last)
      assert acting_as(:owner) { run.reload.retry }
      run.reload.execute_now
    end

    def call_as(presence, act = "close", **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/#{act}.json", params: { code: CODE, **body }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
