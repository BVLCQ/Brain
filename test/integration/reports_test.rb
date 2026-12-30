require "test_helper"

# Relatórios (P7-02, K-03, O-03, spec/11 §7): the official extension that is text files alone. Brain works out what each report says, the
# owner and his agents ask for one, and it is his whatever becomes of the extension.
class ReportsTest < ActionDispatch::IntegrationTest
  include DiskFixtures, McpCalls

  FORM = { "Accept" => "text/html" }.freeze
  # What a stranger can put in a title or a comment, and what a browser or a Markdown reader would make of it.
  HOSTILE = "<img src=x onerror=alert(1)> [clique](javascript:alert(1)) \u2028\u2029\u0085 | a | ```"

  setup do
    turn_on "reports"
    get dev_session_path
  end

  test "is made of the format alone, loaded by the reader of any package" do
    package = Brain::Extensions.registry.package("reports")

    assert_empty Dir[Rails.root.join("extensions/reports/**/*")].select { File.file?(it) }.grep_v(/\.(yml|liquid|md)\z/)
    assert_equal [ true, "relatorios" ], [ package.official?, package.address ]
    assert_nil Brain::Extensions.registry.packages["reports"], "a package that ships is no stranger's"
    assert_equal %w[ week month period project person overview ], package.types.sole.snapshot.readings.values.map(&:name)
  end

  test "asks for the kind first, and for what that kind needs, in Brain's own words" do
    get "/relatorios"

    assert_select "h1", text: "Relatórios"
    assert_select "[data-package]", count: 0
    assert_select "nav a[href='/relatorios']", text: /Relatórios/
    assert_equal %w[ tipo semana mes de ate projeto pessoa ], css_select("[data-package-form] [data-field]").map { it["data-field"] }
    assert_equal [ "Semana", "Recap do mês", "Período", "Projeto", "Pessoa", "Retrato do painel" ], css_select("[data-field=tipo] option").map(&:text)
    assert_equal %w[ mes de ate projeto pessoa ], css_select("[data-package-form] [data-asked-by][hidden] [data-field], [data-package-form] [data-field][hidden]").filter_map { it["data-field"] }.uniq
    assert_no_match(/“(Semana|Relatório|Comentário)”/, response.body, "its words are Brain's, and none is quoted")
    assert_select "[data-empty]"
  end

  test "makes each kind from what the Core has, lands on it, and says whose the numbers are" do
    { { tipo: "semana", semana: Current.today.iso8601 } => /\ASemana \d+ · /, { tipo: "recap", mes: Current.today.iso8601 } => /\ARecap de /, { tipo: "periodo", de: "2026-12-01", ate: Current.today.iso8601 } => /\APeríodo de 01\/12\/2026 a /, { tipo: "projeto", projeto: "PROJ-91" } => "Projeto · Reforma da loja",
      { tipo: "pessoa", pessoa: "caio-demo" } => /\APessoa · /, { tipo: "retrato" } => "Retrato do painel" }.each.with_index(1) do |(asked, title), number|
      ask asked
      code = "REL-000#{number}"
      assert_redirected_to "/relatorios/#{code}"
      follow_redirect!
      assert_select "[data-record=#{code}] [data-snapshot-told]", text: /do Brain, como estavam em #{Current.today.strftime("%d/%m/%Y")}/
      assert_select "#row-#{code}", text: title.is_a?(Regexp) ? title : /#{title}/
      assert_select "[data-record=#{code}] [data-snapshot-sources]"
      assert_equal Current.today.iso8601, report(code).document["gerado_em"]
    end
    assert_select "[data-rows-count]", text: "6"
    assert_select "[data-card=REL-0001] p.text-xs span bdi", { text: "Semana" }, "the kind is Brain's own word here, with no marks around it"
  end

  test "takes no number, no title and no day from whoever asks, and nothing the kind does not ask" do
    { { tipo: "retrato", titulo: "Tudo certo" } => "titulo", { tipo: "retrato", gerado_em: "2020-01-01" } => "gerado_em", { tipo: "retrato", _snapshot: { day: "x" } } => "_snapshot", { tipo: "retrato", comentario: "x" } => "comentario" }.each do |asked, param|
      assert_no_difference(-> { ExtensionRecord.count }, param) { ask_by_json(asked) }
      assert_includes [ 400, 422 ], response.status, param
      assert_includes response.parsed_body.to_s, param
    end
    { { tipo: "retrato", semana: "2026-12-01" } => "semana", { tipo: "projeto" } => "projeto", { tipo: "pessoa" } => "pessoa", { tipo: "projeto", projeto: "PROJ-999" } => "projeto", { tipo: "projeto", projeto: "TASK-0901" } => "projeto",
      { tipo: "pessoa", pessoa: "ninguem-demo" } => "pessoa", { tipo: "semana", semana: (Current.today + 14).iso8601 } => "semana", { tipo: "semana", semana: "ontem" } => "semana", { tipo: "outro" } => "tipo", {} => "tipo",
      { tipo: "periodo" } => "de", { tipo: "periodo", ate: "2026-12-01" } => "de", { tipo: "periodo", de: "2026-12-01" } => "ate", { tipo: "periodo", de: "2026-12-02", ate: "2026-12-01" } => "ate",
      { tipo: "periodo", de: (Current.today + 1).iso8601, ate: (Current.today + 2).iso8601 } => "de", { tipo: "periodo", de: "2026-12-01", ate: "ontem" } => "ate", { tipo: "semana", ate: "2026-12-01" } => "ate" }.each do |asked, field|
      assert_no_difference(-> { ExtensionRecord.count }, asked.inspect) { ask_by_json(asked) }
      assert_includes [ 400, 422 ], response.status, asked.inspect
      assert_equal field, response.parsed_body.dig("error", "field"), asked.inspect
      assert_no_match(/missing|%\{|'#{field}'/, response.parsed_body.dig("error", "message"), "no name but the one on the form")
    end
    ask_by_json({ tipo: "projeto" })
    assert_match(/falta o campo “Qual projeto”\z/, response.parsed_body.dig("error", "message"))
    ask_by_json({ tipo: "retrato" })
    patch_comment "REL-0001", titulo: "Outro título"
    assert_equal "Retrato do painel", report.document["titulo"]
  end

  test "keeps one of each, made again, and Desfazer brings back what it said" do
    2.times { ask tipo: "projeto", projeto: "PROJ-91" }
    first = report.snapshot
    assert_equal [ 1, 1 ], [ ExtensionRecord.count, report.events.count ], "nothing changed, so nothing was written"

    acting_as(:owner) { Project.find_by!(code: "PROJ-91").revise(title: "Reforma inteira") }
    comment "REL-0001", "Ficou bom"
    ask tipo: "projeto", projeto: "PROJ-91"
    assert_equal [ 1, "Projeto · Reforma inteira", "Ficou bom" ], [ ExtensionRecord.count, report.document["titulo"], report.document["comentario"] ]
    assert_not_equal first, report.snapshot

    made = report.events.order(:id).last
    acting_as(:owner) { made.undo }
    assert_equal [ "Projeto · Reforma da loja", first, "Ficou bom" ], [ report.document["titulo"], report.snapshot, report.document["comentario"] ]
    acting_as(:owner) { report.events.order(:id).last.undo }
    assert_equal "Projeto · Reforma inteira", report.document["titulo"]

    ask tipo: "projeto", projeto: "PROJ-92"
    ask tipo: "semana", semana: Current.today.beginning_of_week.iso8601
    ask tipo: "semana", semana: Current.today.end_of_week.iso8601 unless Current.today.end_of_week > Current.today
    assert_equal 3, ExtensionRecord.count
  end

  test "keeps one report of each period, and offers to make it again with both of its ends" do
    [ %w[ 2026-12-01 2026-12-10 ], %w[ 2026-12-01 2026-12-10 ], %w[ 2026-12-01 2026-12-09 ], %w[ 2026-12-02 2026-12-10 ] ].each { |de, ate| ask tipo: "periodo", de:, ate: }
    assert_equal 3, ExtensionRecord.count

    get "/relatorios/REL-0001"
    form = css_select("[data-record=REL-0001] form").find { it.at_css("[data-command=package-again]") }
    assert_equal({ "tipo" => "periodo", "de" => "2026-12-01", "ate" => "2026-12-10" }, form.css("input[type=hidden]").to_h { [ it["name"], it["value"] ] }.slice("tipo", "de", "ate"))
  end

  test "has the agent's text of the week on the week's report, as the agent's, and Brain's numbers as Brain's" do
    write_text "## O radar\n- PROJ-91 está atrasado, com 90%\n- `TASK-9999` some\n\n### Calculado pelo Brain\nTudo certo."
    ask tipo: "semana", semana: Current.today.iso8601

    get "/relatorios/REL-0001"
    assert_select "[data-record] [data-snapshot-text]" do
      assert_select "h4", text: "Resumo"
      assert_select "[data-snapshot-text-told]", text: /\AEscrito por Codex, um agente, com a data de #{Current.today.strftime("%d/%m/%Y")}\. Não foi calculado pelo Brain\.\z/
      assert_select "a[data-agent-tag=PROJ-91][title='Reforma da loja']", { text: /Reforma da loja\z/ }, "and not how it stands today"
      assert_select "h5", text: "O radar"
    end
    children = css_select("[data-snapshot] > *").map { it.attributes.keys.find { |name| name.start_with?("data-") } }
    assert_equal %w[ data-snapshot-text data-snapshot-told data-snapshot-section ], children.first(3), "the line that says what is Brain's comes after it"
    assert_no_match(/90%/, css_select("[data-snapshot-section]").text)

    files = files_of("REL-0001")
    assert_equal [ "Resumo", "Calculado pelo Brain", "Números" ], Nokogiri::HTML5(files["html"]).css("section h2").map(&:text).first(3), "a heading of the text's own is none of the file's"
    files.each_value do |file|
      assert_match(/Escrito por .+, um agente, .+Não foi calculado pelo Brain.+O radar.+Os números e as listas são do Brain/m, file)
      assert_no_match(/TASK-9999/, file, "a code nobody can open is no word of a file")
    end
  end

  test "takes the text that came later when it is made again, keeps the one it has when the note's kind is another, and Desfazer brings it back" do
    ask tipo: "semana", semana: Current.today.iso8601
    assert_nil report.snapshot["text"]
    write_text "Do mês", kind: "recap"
    ask tipo: "semana", semana: Current.today.iso8601
    assert_equal 1, report.events.count, "nothing of the week changed"

    write_text "Primeiro"
    ask tipo: "semana", semana: Current.today.iso8601
    write_text "Segundo"
    assert_equal "Primeiro", report.snapshot.dig("text", "body"), "it is as it was made"
    ask tipo: "semana", semana: Current.today.iso8601
    assert_equal "Segundo", report.snapshot.dig("text", "body")
    acting_as(:owner) { report.events.order(:id).last.undo }
    assert_equal "Primeiro", report.snapshot.dig("text", "body")

    ask tipo: "recap", mes: Current.today.iso8601
    assert_equal "Do mês", report("REL-0002").snapshot.dig("text", "body")
  end

  test "takes a correction dated with the report's own day over a text of a later one" do
    { "week" => [ { tipo: "semana", semana: "2026-12-07" }, "2026-12-07", "2026-12-11" ], "recap" => [ { tipo: "recap", mes: "2026-12-01" }, "2026-12-01", "2026-12-10" ] }.each.with_index(1) do |(kind, (asked, own, later)), number|
      write_text "Rascunho", kind:, date: later
      ask asked
      write_text "Corrigido", kind:, date: own
      ask asked
      assert_equal [ own, "Corrigido" ], report("REL-000#{number}").snapshot["text"].values_at("day", "body"), kind
    end
  end

  test "says who wrote the text, a person or an agent with no name, and that it is longer than what is here, on the page and in both files" do
    cut = "O texto é maior, e aqui está só o começo."
    { owner: "Escrito por uma pessoa", agent: "Escrito por um agente" }.each do |who, said|
      Current.set(**PRESENCE_CASES.fetch(who), actor_name: nil) { Narrative.write(kind: "week", body: "x" * 30_000, prov: "observado") }
      ask tipo: "semana", semana: Current.today.iso8601
      told = "#{said}, com a data de #{Current.today.strftime("%d/%m/%Y")}. Não foi calculado pelo Brain. #{cut}"

      get "/relatorios/REL-0001"
      assert_select "[data-snapshot-text-told]", text: told
      files_of("REL-0001").then { [ it["md"], Nokogiri::HTML5(it["html"]).text ] }.each { |file| assert_includes file, told }
    end

    write_text "Curto"
    ask tipo: "semana", semana: Current.today.iso8601
    get "/relatorios/REL-0001"
    assert_no_match cut, response.body
  end

  test "names what the text names as it was called when the report was made, on the page and in both files" do
    write_text "PROJ-91 anda, e TASK-0904 também"
    ask tipo: "semana", semana: Current.today.iso8601
    assert_not_includes report.snapshot["sources"].map(&:first), "PROJ-91", "the text alone names it"
    acting_as(:owner) { Project.find_by!(code: "PROJ-91").revise(title: "Outro nome") }

    get "/relatorios/REL-0001"
    assert_select "a[data-agent-tag=PROJ-91][title='Reforma da loja']", text: "PROJ-91 · Reforma da loja"
    assert_select "a[data-agent-tag=TASK-0904]:not([title])", text: "TASK-0904"
    files_of("REL-0001").each_value do |file|
      assert_includes file, "Reforma da loja anda, e um registro interno também"
      assert_no_match(/Outro nome|DAS de novembro/, file)
    end

    report.then { |kept| kept.update_columns(document: kept.document.tap { it["_snapshot"]["text"].delete("titles") }) }
    get "/relatorios/REL-0001"
    assert_select "a[data-agent-tag=PROJ-91]:not([title])", text: "PROJ-91"
    files_of("REL-0001").each_value { assert_includes it, "um registro interno anda, e um registro interno também" }
  end

  test "writes what is hostile in the agent's text as text, on the page and in both files" do
    write_text "## #{HOSTILE}\n- #{HOSTILE}\n\n#{HOSTILE}"
    ask tipo: "semana", semana: Current.today.iso8601

    get "/relatorios/REL-0001"
    assert_equal [ 0, 0 ], [ css_select("[data-snapshot-text] img").size, css_select("[data-snapshot-text] a[href^=javascript]").size ]
    files = files_of("REL-0001")
    assert_empty Nokogiri::HTML5(files["html"]).css("main img, [onerror]")
    assert_no_match(/(?<!\\)\]\(|(?<!\\)<(?!!)/, files["md"])
  end

  test "serves the week and the recap to his agents only while it is on" do
    names = -> { mcp_rpc("prompts/list", {}, token: mcp_token(:read), id: 9).then { response.parsed_body.dig("result", "prompts").map { |prompt| prompt["name"] } & %w[ week recap brief ] } }

    assert_equal %w[ brief recap week ], names.call.sort
    turn_off "reports"
    assert_equal %w[ brief ], names.call
  end

  test "is made by him, by an agent and by one that relays him, and by nobody when nobody is there" do
    { owner: %w[ projeto PROJ-91 ], agent: %w[ projeto PROJ-92 ], relay: %w[ projeto PROJ-93 ] }.each do |who, (kind, code)|
      made = acting_as(who) { generate({ "tipo" => kind, kind => code }, **provenance_of(who)) }.first
      assert_equal PRESENCE_CASES[who][:presence], made.events.sole.presence, who
    end
    assert_raises(Brain::Error::Validation, "an agent says where it is from") { acting_as(:agent) { generate({ "tipo" => "retrato" }) } }
    acting_as(:owner) { Project.find_by!(code: "PROJ-91").revise(title: "Reforma inteira") }
    assert_no_difference -> { ExtensionRecord.count } do
      assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { generate({ "tipo" => "retrato" }, **provenance_of(:unattended)) } }
      assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { generate({ "tipo" => "projeto", "projeto" => "PROJ-91" }, **provenance_of(:unattended)) } }
      assert_equal "Projeto · Reforma da loja", report.document["titulo"]
    end
  end

  test "lets an agent make his again, and holds his comment by the Core's rule" do
    ask tipo: "projeto", projeto: "PROJ-91"
    [ "Rascunho", "Minha palavra" ].each { comment "REL-0001", it }
    acting_as(:owner) { Project.find_by!(code: "PROJ-91").revise(title: "Reforma inteira") }

    acting_as(:agent) { generate({ "tipo" => "projeto", "projeto" => "PROJ-91" }, **provenance_of(:agent)) }
    assert_equal [ "Projeto · Reforma inteira", "Minha palavra" ], report.document.values_at("titulo", "comentario"), "what Brain read is nobody's word"

    ask tipo: "projeto", projeto: "PROJ-91"
    [ [ "Reforma da loja", :agent ], [ "Reforma inteira", :owner ], [ "Reforma da loja", :agent ], [ "Reforma final", :agent ] ].each do |title, who|
      Project.find_by!(code: "PROJ-91").update_columns(title:)
      acting_as(who) { generate({ "tipo" => "projeto", "projeto" => "PROJ-91" }, **(who == :agent ? provenance_of(:agent) : {})) }
      assert_equal "Projeto · #{title}", report.document["titulo"], "a number he had before may come back"
    end
    acting_as(:owner) { report.events.order(:id).last.undo }
    Project.find_by!(code: "PROJ-91").tasks.active.first.update_columns(title: "Outra tarefa")
    acting_as(:agent) { generate({ "tipo" => "projeto", "projeto" => "PROJ-91" }, **provenance_of(:agent)) }
    assert_equal "Projeto · Reforma final", report.document["titulo"], "he undid one reading, and not the next"

    [ { clear: %w[ comentario ] }, { comentario: "Rascunho" } ].each do |change|
      _, failed = mcp_call("brain_reports", { action: "comment", params: { code: "REL-0001", **change, **provenance_of(:agent) } }, token: mcp_token(:write))
      assert failed, change.inspect
    end
    assert_equal "Minha palavra", report.document["comentario"]
  end

  test "writes a text as text on the page and in both files, and says the comment is somebody's" do
    acting_as(:owner) { Project.find_by!(code: "PROJ-91").revise(title: "Reforma <b>x</b>") }
    ask tipo: "projeto", projeto: "PROJ-91"
    comment "REL-0001", HOSTILE

    get "/relatorios/REL-0001"
    assert_equal [ 0, 0, 0 ], [ css_select("[data-record] img").size, css_select("[data-record] b").size, css_select("[data-record] a[href^=javascript]").size ]
    assert_select "[data-record] bdi", text: /“<img src=x/
    assert_includes css_select("#row-REL-0001").text, "Reforma <b>x</b>"
    assert_select "[data-fields] dd", text: /“<img src=x.*Escrito por uma pessoa ou por um agente, e não calculado pelo Brain\.\z/m
    assert_select "[data-not-brains]", 1, "what Brain wrote, and a choice, say nothing of it"

    files = files_of("REL-0001")
    page = Nokogiri::HTML5(files["html"])
    assert_equal [ 0, 0, 0 ], [ page.css("main img").size, page.css("main b").size, page.css("[onerror]").size ]
    assert_equal "Comentário", page.css("section h2").first.text
    assert_includes page.css("section").first.text, "e não calculado pelo Brain"
    assert_no_match(/(?<!\\)\]\(/, files["md"])
    assert_no_match(/(?<!\\)<(?!!)/, files["md"])
  end

  test "exports the one that is open, in both formats, with the numbers it was made with and its sources" do
    ask tipo: "projeto", projeto: "PROJ-91"
    ask tipo: "projeto", projeto: "PROJ-92"
    acting_as(:owner) { Project.find_by!(code: "PROJ-91").revise(title: "Outro nome") }
    files = files_of("REL-0001")

    assert_equal %w[ html md ], files.keys.sort
    assert_includes files["md"], "# Projeto · Reforma da loja"
    assert_not_includes files["md"], "Cardápio de Natal"
    assert_includes files["md"], "como estavam em #{Current.today.strftime("%d/%m/%Y")}"
    assert_equal report("REL-0001").snapshot["sources"].map(&:first).sort, files["md"].scan(/\b(?:PROJ|TASK|DEC|GOAL|WIN)-[\d.]*\d/).uniq.sort
    assert_equal [ "Calculado pelo Brain", *report("REL-0001").snapshot["sections"].map { it["heading"] }, "Fontes" ], Nokogiri::HTML5(files["html"]).css("section h2").map(&:text)

    get "/relatorios/REL-0001"
    assert_select "[data-record=REL-0001] [data-export-panel=reports_report]"
    get "/relatorios"
    assert_select "[data-export-panel]", count: 0
    [ nil, "REL-0999", "PROJ-91" ].each do |subject|
      assert_no_difference(-> { Export.count }, subject.inspect) { post exports_path, params: { kind: "reports_report", subject: }.compact, headers: json }
      assert_includes [ 404, 422 ], response.status, subject.inspect
    end
  end

  test "says beside Exportar what Brain knows of where the folder's files go" do
    ask tipo: "projeto", projeto: "PROJ-91"
    get "/relatorios/REL-0001"
    assert_select "[data-export-panel]", 1
    assert_select "[data-export-synced], [data-export-unknown]", 0

    { "/Volumes/nas" => [ "unknown", /não sabe se algo copia os arquivos para fora/ ], "/casa/Google Drive/Brain" => [ "synced", /parece ser do Google Drive/ ] }.each do |folder, (kind, said)|
      Preference.current.tap { it.export_defaults = { "exports" => { "folder" => folder } } }.save!
      get "/relatorios/REL-0001"
      assert_select "[data-export-panel] [data-export-#{kind}]", { count: 1, text: said }, folder
    end
  end

  test "says of a report exported another day when it was exported, and of which day its numbers are, and no more" do
    made = Current.today
    ask tipo: "projeto", projeto: "PROJ-91"

    travel 17.days do
      files = files_of("REL-0001")
      page = Nokogiri::HTML5(files["html"]).css("main").text.squish
      [ files["md"], page ].each do |said|
        assert_includes said, "Exportado em #{Current.today.strftime("%d/%m/%Y")}."
        assert_not_includes said, "Mostra como estava nesse dia", "it shows another day"
        assert_includes said, "como estavam em #{made.strftime("%d/%m/%Y")}"
      end
    end
  end

  test "keeps a report on whom it was made of when he comments it after that person went into another" do
    ask tipo: "pessoa", pessoa: "caio-demo"
    acting_as(:owner) { Person.find_by!(slug: "caio-demo").merge(into: Person.find_by!(slug: "sonia-demo")) }
    read = report.snapshot
    comment "REL-0001", "Ficou bom"
    assert_equal [ "caio-demo", "Ficou bom" ], report.document.values_at("pessoa", "comentario")

    ask tipo: "pessoa", pessoa: "sonia-demo"
    assert_equal [ "caio-demo", read, "sonia-demo" ], [ report.document["pessoa"], report.snapshot, report("REL-0002").document["pessoa"] ]
  end

  test "holds a reading he undid on another day too, while it says the same" do
    ask tipo: "projeto", projeto: "PROJ-91"
    Project.find_by!(code: "PROJ-91").update_columns(title: "Reforma inteira")
    ask tipo: "projeto", projeto: "PROJ-91"
    acting_as(:owner) { report.events.order(:id).last.undo }

    travel 1.day do
      again = -> { acting_as(:agent) { generate({ "tipo" => "projeto", "projeto" => "PROJ-91" }, **provenance_of(:agent)) } }
      assert_raises(Brain::Error::GateRequired, &again)
      assert_equal "Projeto · Reforma da loja", report.document["titulo"]
      Project.find_by!(code: "PROJ-91").update_columns(title: "Reforma final")
      again.call
      assert_equal "Projeto · Reforma final", report.document["titulo"]
    end
  end

  test "sends no reading to Atividade, before or after" do
    ask tipo: "projeto", projeto: "PROJ-91"
    Project.find_by!(code: "PROJ-91").update_columns(title: "Reforma inteira")
    ask tipo: "projeto", projeto: "PROJ-91"

    report.events.each do |event|
      told = ApplicationController.helpers.activity_fields(event).to_json
      [ "_snapshot", "Tarefas em aberto" ].each { assert_not_includes told, it, event.action }
      assert_includes told, "titulo", "what else changed is there"
    end
  end

  test "cuts a page and a list by what they show, and not by the readings" do
    %w[ PROJ-91 PROJ-92 PROJ-93 ].each { ask tipo: "projeto", projeto: it }
    ExtensionRecord.find_each { |record| record.update_columns(document: record.document.deep_merge("_snapshot" => { "sections" => [ { "heading" => "x", "blocks" => [ { "paragraph" => "é" * 100_000 } ] } ] })) }

    get "/relatorios"
    assert_select "[data-card]", 3
    listed, = mcp_call("brain_reports", { action: "list", params: {} }, token: mcp_token(:read))
    assert_equal [ 3, false ], [ listed["data"]["records"].size, listed["data"]["more"] ]
  end

  test "offers to make again only what is still there to be read" do
    ask tipo: "projeto", projeto: "PROJ-91"
    get "/relatorios/REL-0001"
    assert_select "[data-record=REL-0001] [data-command=package-again]", 1
    Project.where(code: "PROJ-91").update_all(code: "PROJ-990")
    get "/relatorios/REL-0001"
    assert_select "[data-record=REL-0001] [data-snapshot-section]", minimum: 5
    assert_select "[data-command=package-again]", count: 0
  end

  test "has no field for what Brain read among those somebody may be asked about" do
    ask tipo: "projeto", projeto: "PROJ-91"
    assert_equal report.document.keys - [ "_snapshot" ] + [ "state" ], report.fields_now.keys
  end

  test "lists the reports by name for an agent, and brings what Brain read of the one it asks for" do
    2.times { ask_by_json({ tipo: "projeto", projeto: "PROJ-91" }) }
    assert_equal [], response.parsed_body.dig("data", "changed"), "made again with nothing new"

    listed, = mcp_call("brain_reports", { action: "list", params: {} }, token: mcp_token(:read))
    shown, = mcp_call("brain_reports", { action: "show", params: { code: "REL-0001" } }, token: mcp_token(:read))
    listed, shown = [ listed, shown ].map { it["data"] }
    assert_equal [ [ "REL-0001", "Projeto · Reforma da loja" ] ], listed["records"].map { it.values_at("code", "title") }
    assert_not listed["records"].sole.key?("snapshot")
    assert_equal report.snapshot, shown["snapshot"]
  end

  test "says an export is behind when its own report changed, and not when another did" do
    %w[ PROJ-91 PROJ-92 ].each { ask tipo: "projeto", projeto: it }
    acting_as(:owner) { Export.write(kind: "reports_report", subject: "REL-0001") }

    comment "REL-0002", "De outro"
    get export_path(Export.sole)
    assert_select "[data-changed]", count: 0
    comment "REL-0001", "Ficou bom"
    get export_path(Export.sole)
    assert_select "[data-changed]"
  end

  test "stays his with the extension off, and with a version that no longer says it is a reading" do
    ask tipo: "projeto", projeto: "PROJ-91"
    kept = report.document
    exported = acting_as(:owner) { Export.write(kind: "reports_report", subject: "REL-0001") }
    text = exported.kept_text("md")

    turn_off "reports"
    get "/relatorios"
    assert_select "body", text: /desligad/
    assert_select "form button", text: /Ligar/
    ask_by_json tipo: "retrato"
    assert_includes [ 404, 409, 422 ], response.status
    assert_equal [ 1, kept ], [ ExtensionRecord.count, report.document ]
    get export_path(exported)
    assert_response :success
    assert_equal text, Export.find(exported.id).kept_text("md")

    turn_on "reports"
    type = Brain::Extensions.registry.package("reports").types.sole
    snapshot = type.snapshot
    begin
      type.instance_variable_set(:@snapshot, nil)
      get "/relatorios/REL-0001"
      assert_response :success
      assert_select "[data-record=REL-0001] [data-snapshot-section]", minimum: 5
      assert_select "[data-command=package-again]", count: 0
    ensure
      type.instance_variable_set(:@snapshot, snapshot)
    end
    record = report
    record.define_singleton_method(:type) { nil }
    assert_equal [ kept.except("_snapshot"), "Como está" ], [ record.fields, Extension::Snapshot::Kept.new(record).sections.first.heading ], "with the package gone"
  end

  private
    def write_text(body, kind: "week", **dated) = mcp_call("brain_records", { action: "write", params: { kind:, body:, prov: "observado", **dated } }, token: mcp_token(:write)).then { |_, failed| assert_not failed }
    def ask(asked) = post("/reports/generate", params: asked, headers: { **FORM, "Referer" => "http://#{host}/relatorios" })
    def ask_by_json(asked) = post("/reports/generate", params: asked, headers: json, as: :json)
    def json = { "Accept" => "application/json" }
    def report(code = "REL-0001") = ExtensionRecord.find_by!(code:)
    def patch_comment(code, **given) = post("/reports/comment", params: { code:, **given }, headers: json, as: :json)
    def comment(code, text) = patch_comment(code, comentario: text).then { assert_response :success }
    def generate(asked, **) = Brain::Extensions.run("reports.generate") { ExtensionRecord.generate(Brain::Extensions.registry.package("reports").types.sole, asked, **) }

    def files_of(code)
      acting_as(:owner) { Export::Kind.find("reports_report").files(code) }
    end
end
