require "test_helper"

# The copies of an opportunity's documents in the Fontes of its folder on his Drive (P6-06e, J-05, spec/06 §7): one at a time, with his yes to that very
# document, in person or relayed in his words, and out again the same way. The agent and the Drive are fake.
class OpportunityCopiesTest < ActionDispatch::IntegrationTest
  include FakeCopies, QueryCounting

  setup :let_agents_bring_all

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/pastas" }.freeze
  CODE, PAPER, NAME = "OPP-0091", "SRC-0902", "SRC-0902 — planta-da-reforma.md"
  TEXT = Rails.root.join("test/fixtures/files/planta-da-reforma.md").read.freeze

  setup do
    open_the_drive
    ask "make", original: nil
    accept "folder_send"
    link PAPER
    turns.clear
  end

  test "copies one with his yes to its whole text, in a Fontes made once, and puts it in the trash with another" do
    ask "copy_make"
    assert_response :unprocessable_content
    assert_empty sends
    assert_select "[data-gate-payload] li" do |lines|
      assert_equal TEXT.lines(chomp: true), lines.map { it.text.strip }.first(TEXT.lines.size)
    end
    assert_select "[data-document-notes]", /Copia para a subpasta Fontes/
    assert_select "[data-document-notes]", /Quem já vê a pasta vê também/
    assert_select "[data-document-destination]", /a subpasta Fontes da pasta #{folder} do seu Drive, pelo agente Claude Code/

    accept
    assert_equal %i[ look_copies shelve copy look_copies ], copy_turns
    assert_equal [ [ NAME, shelves.keys.sole, TEXT, "text/markdown" ] ], files.values.map { it.values_at("name", "parent", "text", "type") }
    assert_equal folder, shelves.values.sole["parent"]
    assert_equal "O seu agente diz que a cópia está em Fontes, com o texto que você aprovou.", outcome
    assert_equal [ "there", true, true, false ], shown.values_at("state", "made_by_brain", "as_left", "unsure")

    ask "copy_remove"
    assert_match "O original continua no Brain", response.body
    assert_match "A subpasta Fontes fica", response.body
    accept
    assert_equal [ {}, 1 ], [ files, shelves.size ]
    assert_equal %i[ look_copies bin look_copies ], copy_turns.last(3)
    assert_equal [ "none", false ], shown.values_at("state", "made_by_brain")
    assert_equal %w[ door_setting_copy_asked door_setting_copy_trash_asked ], Event.where("action LIKE 'door_setting_copy%'").order(:id).pluck(:action)
    assert Original.find_by!(code: PAPER).processed?
  end

  test "a second document goes in the same Fontes, even while Drive's search does not find it yet" do
    copy
    self.late = true
    link "SRC-0903"
    copy "SRC-0903"
    assert_equal [ 1, 2, 1 ], [ shelves.size, files.size, copy_turns.count(:shelve) ]
    assert_equal "concluido", sends.last.status
  end

  test "a meeting, a conversation, a snapshot, a note, a video, one not read yet and one discarded never go, whoever asks" do
    acting_as(:owner) { originals(:manual_forno).discard(reason: "repetido") }
    refused = { "SRC-0901" => "Só documentos sobem", "SRC-0904" => "Só documentos sobem", "SRC-0905" => "não está ligado" }
    refused.each do |original, why|
      link original
      ask "copy_make", original: original
      assert_match why, CGI.unescapeHTML(response.body), original
    end

    paper = originals(:planta_reforma)
    { { kind: "notes" } => "Só documentos", { kind: "videos" } => "Só documentos", { kind: "connectors" } => "Só documentos", { status: "inbox" } => "caixa de entrada" }.each do |now, why|
      was = paper.attributes.slice("kind", "status")
      paper.update_columns(now)
      ask "copy_make"
      assert_match why, CGI.unescapeHTML(response.body), now.to_s
      paper.update_columns(was)
    end
    Original.where(id: paper).update_all(origin: "instantaneo")
    ask "copy_make"
    assert_match "Só documentos", response.body
    assert_empty sends
    assert_empty copy_turns
  end

  test "what the agent cannot copy whole is refused before his yes, with what he can do" do
    {
      "projeto.pdf" => [ "%PDF-1.7 demo", "só consegue copiar arquivo de texto" ], "longo.md" => [ "farinha " * 4_000, "grande demais" ], "aspas.csv" => [ "\"pão\",\"5\"\n" * 1_500, "grande demais" ],
      "vazio.txt" => [ " \n", "não tem texto nenhum" ], "oculto.txt" => [ "pão\u200Bde queijo", "não se veem" ], "separador.txt" => [ "um\u2028dois", "não se veem" ], "linha.txt" => [ "um\u0085dois", "não se veem" ],
      "latin.txt" => [ "p\xE3o".b, "não se veem" ]
    }.each do |name, (text, why)|
      original = paper(name, text)
      ask "copy_make", original: original.code
      assert_match why, CGI.unescapeHTML(response.body), name
    end
    assert_empty sends

    original = paper("lista.csv", "item;preço\r\n\"pão\" 🥖;5\r\n")
    copy original.code
    assert_equal [ "concluido", "text/csv", "item;preço\r\n\"pão\" 🥖;5\r\n" ], [ sends.last.status, *files.values.sole.values_at("type", "text") ]
  end

  test "one that is discarded, or found to be a meeting, after his yes does not go" do
    ask "copy_make"
    accept run: false
    originals(:planta_reforma).update_columns(kind: "meetings")
    sends.last.execute_now
    assert_equal [ "falhou", [] ], [ sends.last.status, copy_turns ]
    assert_empty files
  end

  test "one found to be a meeting while the agent looks does not go" do
    put "Fontes", parent: folder
    self.bends = ->(document, _) { document.tap { originals(:planta_reforma).update_columns(kind: "meetings") } }
    copy
    assert_equal [ "falhou", %i[ look_copies ] ], [ sends.last.status, copy_turns ]
    assert_match "Só documentos sobem", outcome
  end

  test "one that is no source of this opportunity does not go in its folder" do
    ask "copy_make", original: "SRC-0903"
    assert_match "não está ligado a esta oportunidade", response.body
    acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).add_evidence(source: "SRC-0903", prov: "doc") }
    ask "copy_make", original: "SRC-0903"
    assert_select "[data-gate-payload]"
  end

  test "uses a file that was there, by its code or by its own name, and never changes it nor takes it out" do
    shelf = put("fontes", parent: folder)
    [ "src 902 planta.pdf", "SRC-0902 — outro.md", "planta-da-reforma.md" ].each do |name|
      drive.reject! { |_, it| it["file"] }
      his = put_file(name, parent: shelf, text: "Meu texto")
      copy
      assert_equal [ [ his ], "Meu texto" ], [ files.keys, files[his]["text"] ], name
      assert_match "Já havia em Fontes", outcome
      assert_equal [ "there", false ], shown.values_at("state", "made_by_brain"), name
      ask "copy_remove"
      assert_match "só desfaz a cópia que ele mesmo criou", response.body
    end
    assert_not_includes copy_turns, :shelve
  end

  test "makes none when it cannot tell which file, or which Fontes" do
    shelf = put("Fontes", parent: folder)
    2.times { put_file "SRC-0902 (#{it}).md", parent: shelf }
    copy
    assert_match "mais de um arquivo deste documento", outcome
    put "FONTES", parent: folder
    copy
    assert_match "mais de uma subpasta Fontes", outcome
    assert_equal [ "falhou", 2, "many_shelves" ], [ sends.last.status, files.size, sources["state"] ]
  end

  test "a Fontes and a copy he moved or renamed are his, and Brain makes no others" do
    copy
    file, shelf = files.keys.sole, shelves.keys.sole
    { { "name" => "minha planta" } => file, { "parent" => folder } => file, { "name" => "Papéis" } => shelf }.each do |change, id|
      was = drive[id].slice(*change.keys)
      drive[id].merge!(change)
      copy
      assert_equal [ "falhou", 1 ], [ sends.last.status, files.size ], change.to_s
      assert_match "é sua, e o Brain não criou outra", outcome
      drive[id].merge!(was)
    end

    # Nor for another document, whose copy nobody moved.
    link "SRC-0903"
    drive[shelf]["name"] = "Papéis"
    copy "SRC-0903"
    assert_match "A subpasta Fontes que o Brain conhecia está em outro lugar", outcome
    assert_equal [ 0, 1 ], [ shelves.size, files.size ]
    drive[shelf]["name"] = "Fontes"

    copy
    assert_equal "concluido", sends.last.status
  end

  test "a folder made anew has a Fontes of its own, whatever became of the one of before" do
    copy
    drive[folder].merge!("name" => "Encomendas antigas", "parent" => "meu-drive-demo")
    acting_as(:owner) { drive_door.set_root(put("Outras oportunidades", parent: "meu-drive-demo")) }
    ask "make", original: nil
    accept "folder_send"
    assert_equal [ "none", false ], shown.values_at("state", "made_by_brain")
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-copy-last]", 0

    copy
    assert_equal [ "concluido", 2, 2, folder ], [ sends.last.status, shelves.size, files.size, shelves.values.last["parent"] ]
    ask "copy_remove"
    accept
    assert_equal [ 1, shelves.keys.first ], [ files.size, files.values.sole["parent"] ], "the one in the folder of before is not touched"
  end

  test "asks for each once under a yes, and says what nobody knows" do
    { shelve: "Fontes", copy: NAME }.each do |turn, name|
      # The agent died after it made it, and Drive's search does not find it.
      drive.reject! { |_, it| it["file"] || it["name"] == "Fontes" }
      turns.clear
      self.cuts, self.late = [ turn, :after ], true
      copy
      assert_match "O Brain não sabe se a #{turn == :shelve ? "subpasta" : "cópia"}", outcome
      again
      assert_equal [ "falhou", 1, 1 ], [ sends.last.status, copy_turns.count(turn), drive.values.count { it["name"] == name && !it["trashed"] } ], name

      ask "copy_make"
      assert_match "não sabe se foi criada", response.body
      self.cuts = self.late = nil
      accept
      assert_equal [ "concluido", 1, 1 ], [ sends.last.status, shelves.size, files.size ], name
    end
  end

  test "a file that turned up after it was asked for, and that nobody confirmed the agent made, is not said to have been there" do
    half = ->(text) { text.first(20) }
    unread = ->(document, asked) { asked["act"] ? document : document.deep_dup.tap { |it| it[:files].to_a.each { |file| file[:text] = nil } } }
    [ [ { cuts: [ :copy, :after ] }, "concluido", "com o texto que você aprovou" ], [ { mute: true }, "concluido", "com o texto que você aprovou" ],
      [ { cuts: [ :copy, :after ], writes: half }, "falhou", "o texto não é o que você aprovou" ], [ { cuts: [ :copy, :after ], bends: unread }, "falhou", "não conseguiu lê-lo inteiro" ] ].each do |fails, status, says|
      drive.reject! { |_, it| it["file"] || it["name"] == "Fontes" }
      put "Fontes", parent: folder
      fails.each { |what, how| send(:"#{what}=", how) }
      copy
      assert_equal [ status, 1 ], [ sends.last.status, files.size ], says
      assert_unconfirmed says

      # Nor by the yes after it, which finds it there at once.
      self.cuts = self.mute = self.writes = nil
      copy
      assert_equal [ status, 1 ], [ sends.last.status, files.size ], says
      assert_unconfirmed says
      self.bends = nil
    end
  end

  test "one that Drive's search finds only later is not said to have been there either" do
    put "Fontes", parent: folder
    self.cuts, self.late = [ :copy, :after ], true
    copy
    self.cuts = self.late = nil
    copy
    assert_equal [ "concluido", 1 ], [ sends.last.status, files.size ]
    assert_unconfirmed "com o texto que você aprovou"
  end

  test "a name whose accents came apart from their letters is recorded and taken out as any other" do
    original = paper("orçamento da reforma.md".unicode_normalize(:nfd), "Orçamento da reforma")
    self.bends = ->(document, _) { document.deep_dup.tap { |it| [ it[:file], *it[:files] ].compact.each { |file| file[:name] = file[:name].unicode_normalize(:nfd) } } }
    copy original.code
    assert_match "com o texto que você aprovou", outcome
    assert_equal [ "there", true, nil ], shown(original.code).values_at("state", "made_by_brain", "unconfirmed")
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-copy='#{original.code}']", /Copiado pelo Brain, com o texto que ele deixou/

    ask "copy_remove", original: original.code
    accept
    assert_empty files
  end

  test "a long name is cut before its extension" do
    original = paper("#{"planta " * 33}da reforma.md", "Planta")
    copy original.code
    assert_equal [ "concluido", 200, ".md" ], [ sends.last.status, files.values.sole["name"].length, File.extname(files.values.sole["name"]) ]
  end

  test "the Core refuses what is not the very original, whatever the extension hands it" do
    setting, params = drive_door, { "code" => CODE, "original" => PAPER }
    plan = acting_as(:owner) { OpportunityDrive::MakeCopy.plan(params) }
    { "text" => "Ata da reunião", "title" => "ata.md", "name" => "SRC-0902 — ata.md", "type" => "text/plain" }.each do |field, other|
      refused = assert_raises(Brain::Error::Validation, field) { acting_as(:owner) { Doors::Copy::Sending.start(setting, payload: plan.payload.merge(field => other), command: "opportunity_drive.copy_make", params:) } }
      assert_match "não é este documento", refused.message
    end
    assert_empty sends

    # And before the agent writes: the extension still says what he approved, and the original is another now.
    ask "copy_make"
    accept run: false
    originals(:planta_reforma).file.blob.update_columns(filename: "ata.md")
    was = OpportunityDrive::MakeCopy.method(:plan)
    OpportunityDrive::MakeCopy.define_singleton_method(:plan) { |_| plan }
    sends.last.execute_now
    assert_equal [ "falhou", [] ], [ sends.last.status, copy_turns ]
  ensure
    OpportunityDrive::MakeCopy.define_singleton_method(:plan, was) if was
  end

  test "a cut before it wrote leaves nothing behind, and one after Fontes goes on in the same Fontes" do
    self.cuts = [ :copy, :before ]
    copy
    assert_equal [ "falhou", 0, 1 ], [ sends.last.status, files.size, shelves.size ]
    self.cuts = nil
    again
    assert_equal [ "falhou", 0 ], [ sends.last.status, files.size ], "asked to write once under one yes"
    copy
    assert_equal [ "concluido", 1, 1 ], [ sends.last.status, files.size, shelves.size ]
  end

  test "says when the agent wrote another text, and takes that one out too" do
    self.writes = ->(text) { text.first(20) }
    copy
    assert_equal "falhou", sends.last.status
    assert_match "o texto não é o que você aprovou", outcome
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-copy-note]", /um texto diferente/

    self.writes = nil
    ask "copy_remove"
    accept
    assert_empty files
  end

  test "a text the agent could not read whole, or that is not as long as Drive says, is not said to be as approved" do
    [ { text: nil }, { size: 3 }, { size: nil } ].each do |answer|
      drive.reject! { |_, it| it["file"] }
      self.bends = ->(document, asked) { asked["act"] ? document : document.deep_dup.tap { |it| it[:files].to_a.each { |file| file.merge!(answer) } } }
      copy
      assert_match "não conseguiu lê-la inteira", outcome, answer.to_s
    end
    self.bends = nil
  end

  test "does not take out one he edited, renamed or that nobody can read" do
    copy
    file = files.keys.sole
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-command=drive-copy-remove]", 1
    { { "text" => "#{TEXT}mais uma linha" } => "alguém o mudou", { "name" => "planta.md" } => "outro nome", { "text" => nil } => "não conseguiu ler a cópia" }.each do |change, why|
      was = drive[file].slice(*change.keys)
      ask "copy_remove"
      accept run: false
      drive[file].merge!(change)
      sends.last.execute_now
      assert_equal [ "falhou", false ], [ sends.last.status, drive[file]["trashed"] ], why
      assert_match why, outcome
      get "/portfolio/pastas/#{CODE}"
      assert_select "[data-command=drive-copy-remove]", 0 if why == "alguém o mudou"
      drive[file].merge!(was)
      copy
    end
    assert_not_includes copy_turns, :bin
  end

  test "an agent that lies about what it made or trashed is not believed" do
    kept = put("Pasta de receitas", parent: "meu-drive-demo")
    self.bends = ->(document, asked) { document[:file] && asked["act"] == "copy" ? document.merge(file: document[:file].merge(id: kept)) : document }
    copy
    assert_equal "falhou", sends.last.status
    assert_not shown["made_by_brain"]

    self.bends = ->(document, asked) { asked["act"] == "copy" ? { status: "ok", file: { id: "arquivo-que-ninguem-fez", name: asked["name"], parent: asked["shelf"], folder: false, trashed: false } } : document }
    drive.reject! { |_, it| it["file"] }
    self.cuts = nil
    copy
    assert_not shown["made_by_brain"]
  end

  test "his words through an agent need the digest of the text he was shown; alone, or with nobody there, nothing goes" do
    get dev_session_path
    refused = call_as(:agent, original: PAPER, quote: "aprovo")["error"]
    assert_match "Mostre ao dono", refused["message"]
    assert_includes refused["shows"], "Cozinha nova com o forno a lenha no fundo e a vitrine na frente."

    assert_equal "gate_required", call_as(:agent, original: PAPER, digest: refused["digest"], quote: "pode ser").dig("error", "code")
    assert_equal "gate_required", call_as(:agent, original: PAPER, digest: refused["digest"]).dig("error", "code")
    assert_equal "forbidden_presence", call_as(:unattended, original: PAPER, digest: refused["digest"]).dig("error", "code")
    link "SRC-0903"
    assert_match "Mostre ao dono", call_as(:agent, original: "SRC-0903", digest: refused["digest"], quote: "aprovo").dig("error", "message")
    assert_empty sends

    Run.find(call_as(:agent, original: PAPER, digest: refused["digest"], quote: "aprovo").dig("data", "run")).execute_now
    assert_equal [ TEXT ], files.values.pluck("text")
  end

  test "keeps no text and no name of his Drive, nor in the log" do
    log = StringIO.new
    was, Rails.logger = Rails.logger, ActiveSupport::Logger.new(log)
    put_file "segredo da casa.md", parent: put("Fontes", parent: folder), text: "ninguém guarda isto"
    copy
    kept = Doors::Attempt.all.map { it.attributes.to_json }.join
    [ kept, log.string ].each { |text| [ "segredo", "vitrine", "ninguém guarda" ].each { |word| assert_not_includes text, word } }
  ensure
    Rails.logger = was
  end

  test "the page lists each document, why one does not go, and how many stay in Brain" do
    link "SRC-0901"
    link "SRC-0905"
    get dev_session_path
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-copy='SRC-0902'] [data-command=drive-copy-make]", /Copiar para Fontes/
    assert_select "[data-copy='SRC-0905'] [data-copy-refusal]", /caixa de entrada/
    assert_select "[data-copy='SRC-0905'] [data-command]", 0
    assert_select "[data-copy='SRC-0901']", 0
    assert_select "[data-copies-kept]", /Mais 1 fonte fica só no Brain: só documentos sobem/

    acting_as(:owner) { Opportunities::Opportunity.find_by!(code: CODE).change_status("descartada", reason: "ficou para depois") }
    get "/portfolio/pastas/#{CODE}"
    assert_select "[data-command=drive-copy-make]", 0
  end

  test "the documents cost the page the same however many there are" do
    copy
    read = -> { queries_in { OpportunityDrive::Entry.all.each { |it| it.copies.all.each { |copy| it.copies.note(copy) } } } }
    read.call
    few = read.call
    link "SRC-0903"
    link "SRC-0905"
    copy "SRC-0903"
    assert_equal few, read.call
  end

  private
    def folder = drive.keys.find { drive[it]["name"].start_with?("OPP-0091") }
    def copy_turns = turns.filter_map { it[:turn] }
    def sends = Run.where(kind: "copy_send").order(:id)
    def outcome = sends.last.reload.steps.sole.message
    def sources = OpportunityDrive::ShowFolders.call("code" => CODE)["folders"].sole["sources"]
    def shown(original = PAPER) = sources["documents"].find { it["code"] == original }
    # What the run says and what the card says of a file that is there and that Brain does not know who made.
    def assert_unconfirmed(says)
      assert_equal [ "there", false ], shown.values_at("state", "made_by_brain")
      get "/portfolio/pastas/#{CODE}"
      [ outcome, css_select("[data-copy='#{PAPER}'] [data-copy-note]").text ].each do |words|
        assert_match(/#{says}.*nada confirma que foi (o agente|ele) quem o criou.*O Brain não o põe na lixeira/, words)
        assert_no_match(/Já havia/, words)
      end
      assert_select "[data-copy='#{PAPER}'] [data-command=drive-copy-remove]", 0
      assert_no_match(/Já havia/, response.body)
    end

    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    def link(original) = acting_as(:owner) { DocLink.link(target: CODE, ref: original, kind: "fonte") }

    # A document of his, read already and linked to the opportunity.
    def paper(filename, text)
      acting_as(:owner) { Original.capture(io: StringIO.new(text.b), filename:, kind: "documents") }.tap { |it| it.update_columns(status: "processed") && link(it.code) }
    end

    def ask(act, original: PAPER)
      get dev_session_path
      post "/opportunity_drive/#{act}", params: (@asked = { code: CODE, original: }.compact).dup, headers: PAGE
      @act = act
    end

    def accept(kind = "copy_send", run: true)
      post "/opportunity_drive/#{@act}", params: @asked.merge(gate: { ticket: }), headers: PAGE
      assert_response :see_other, response.body.first(2000)
      Run.where(kind:).last.execute_now if run
    end

    def copy(original = PAPER)
      ask("copy_make", original:)
      accept
    end

    def again
      assert acting_as(:owner) { sends.last.retry }
      sends.last.execute_now
    end

    def call_as(presence, **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: presence.to_s }) do
        post "/opportunity_drive/copy_make.json", params: { code: CODE, **body }.to_json, headers: { "Content-Type" => "application/json", "Accept" => "application/json", "Authorization" => "Bearer t" }
      end
      response.parsed_body
    end
end
