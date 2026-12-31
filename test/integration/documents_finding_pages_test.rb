require "test_helper"
require "support/phone_door"

# "Todos os originais" (P3-17; P-26, P-31, the owner's pick B of `documentos-navegar`): one field, filters that add up, the whole choice
# in the address, fifty rows at a time; and the reader's "Aparece em". The page is the owner's, on the computer or on his phone.
class DocumentsFindingPagesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, PhoneDoor

  setup { travel_to Time.utc(2026, 12, 14, 15) }

  test "opens on every original, with the four filters closed and nothing to clear" do
    find_documents

    assert_select "form[role=search] input[type=search][name=q][aria-keyshortcuts='/']"
    assert_equal [ [ "Tipo", "t" ], [ "Pessoa", "e" ], [ "Projeto", "p" ], [ "Período", "i" ] ],
      css_select("a[aria-expanded=false]").map { [ it.text.strip, it["aria-keyshortcuts"] ] }
    assert_equal "5 documentos", total
    assert_select "[data-options], [data-clears], [data-picked], #originals-more", count: 0
    assert_equal 5, css_select("[data-originals] [data-document]").size
  end

  test "says in words what is chosen, ou inside a filter and e between them, each with its way out" do
    find_documents q: "a", tipo: "meetings,documents", pessoa: "marina-demo"

    assert_equal %w[ SRC-0901 SRC-0903 ], codes
    assert_equal "2 documentos com “a” Reuniões ou Documentos e Marina-demo Limpar tudo", css_select("[data-originals-total]").first.parent.text.squish
    assert_select "a[data-picked=meetings][aria-label='Tirar Reuniões'][href=?]", "/documentos?aba=todos&pessoa=marina-demo&q=a&tipo=documents"
    assert_select "a[data-clears][aria-keyshortcuts=l][href=?]", "/documentos?aba=todos"
    assert_select "#originals-filter-kind .badge", text: "2"
  end

  test "opens a filter with its options and their counts, and one with none is off" do
    find_documents q: "obra", abre: "tipo"

    assert_equal [ "Slack 0", "Reuniões 1", "Documentos 0" ], css_select("[data-option]").map { it.text.squish }
    assert_select "button[data-option=slack][disabled]"
    assert_select "a[data-option=meetings][href=?]", "/documentos?aba=todos&abre=tipo&q=obra&tipo=meetings"
    assert_select "#originals-filter-kind[aria-expanded=true][href=?]", "/documentos?aba=todos&q=obra"
  end

  test "draws the same list for the same address, and only the list for the frame" do
    address = documents_path(aba: "todos", tipo: "documents", periodo: "2026-12")
    get dev_session_path
    2.times { get(address) && assert_equal(%w[ SRC-0905 SRC-0903 SRC-0902 ], codes) }

    get address, headers: { "Turbo-Frame" => "originals" }
    assert_equal %w[ SRC-0905 SRC-0903 SRC-0902 ], codes
    assert_select "aside", count: 0
  end

  test "shows fifty at a time, and fifty more at each Mostrar mais" do
    60.times { |number| capture("nota #{number}", filename: "nota-#{number}.md") }
    find_documents

    assert_equal 50, codes.size
    assert_select "#originals-more[aria-keyshortcuts=m][href=?]", "/documentos?aba=todos&mostrar=100", text: "Mostrar mais 15"
    assert_select "[data-originals-limited]", text: "Mostrando 50 de 65, os mais novos primeiro."

    find_documents mostrar: "100"
    assert_equal 65, codes.size
    assert_select "#originals-more", count: 0
  end

  test "says what found nothing, and what to take out" do
    { { q: "zepelim" } => "Nenhum documento com “zepelim”. Tente uma palavra só, ou parte dela.",
      { tipo: "slack", pessoa: "marina-demo" } => "Nenhum documento está em todos esses filtros. Tire um deles.",
      { q: "obra", tipo: "slack" } => "Nenhum documento com “obra” está em todos esses filtros. Tire um deles, ou uma palavra.",
      { q: "dezembro" } => "Nenhum documento com “dezembro”. Tente uma palavra só, ou parte dela. Para ver os documentos de um mês, escolha o ano e o mês em “Período”.",
      { q: "dezembro", periodo: "2026-12" } => "Nenhum documento com “dezembro” está em todos esses filtros. Tire um deles, ou uma palavra." }.each do |chosen, words|
      find_documents(**chosen)
      assert_select "[data-originals-empty]", text: words
    end
  end

  test "writes what he typed, a title and a name as text" do
    acting_as(:agent) { Artifact.write(original: "SRC-0904", kind: "nota", title: "<img src=x onerror=alert(1)>", people: [ "caio-demo" ], prov: "observado", source: "SRC-0904") }
    people(:caio_demo).update_columns(name: "<b>Caio-demo</b>")
    find_documents q: "<img", pessoa: "caio-demo", abre: "pessoa"

    assert_equal %w[ SRC-0904 ], codes
    assert_select "[data-originals] img, [data-options] b, [data-picked] b", count: 0
    assert_select "input[name=q][value=?]", "<img"
    find_documents q: "\"><script>alert(1)</script>"
    assert_select "#originals script, main form script", count: 0
  end

  test "answers an address of any shape" do
    [ "q[]=a&tipo[x]=slack&abre[]=tipo&mostrar[]=9", "mostrar=#{"9" * 400}", "pessoa=%2C%2C_sem%2C&periodo=0000-00&projeto=1", "q=%00%E2%80%A8&abre=id" ].each do |address|
      get dev_session_path
      get "/documentos?aba=todos&#{address}"
      assert_response :success, address
    end
  end

  test "is his alone: no agent's token finds a document here" do
    get documents_path(aba: "todos", q: "obra")
    assert_response :unauthorized

    token = "agente-#{SecureRandom.hex(8)}"
    Brain::BearerAuth.with_tokens(token => { scopes: %w[ read write relay ] }) do
      get documents_path(aba: "todos", q: "obra", format: :json), headers: { "Authorization" => "Bearer #{token}" }
      assert_response :forbidden
      assert_no_match(/Reunião da obra|SRC-0901/, response.body)
    end
  end

  test "finds and filters on his phone, with none of the computer's controls" do
    open_way
    secret, = authorized
    page_of = ->(address) { address.split("?", 2).then { |path, query| Nokogiri::HTML(door("GET", path, cookie: secret, QUERY_STRING: query.to_s).body) } }
    page = page_of.("/documentos?aba=todos&q=obra&abre=pessoa").at_css("main")

    assert_equal [ "SRC-0901" ], page.css("[data-originals] [data-document]").map { it["data-document"] }
    assert_equal [ "Caio-demo 1", "Marina-demo 1" ], page.css("a[data-option]").map { it.text.squish }.sort
    assert_empty page.css("[data-command^=reveal], [data-reveal]")
    assert_equal 5, page_of.("/documentos/SRC-0901").css("[data-places] a").size
  end

  test "leads back from the reader to the list he opened it from, and never out of Documentos" do
    chosen = { q: "marina-demo", tipo: "meetings,documents", abre: "tipo", mostrar: "100" }
    find_documents(**chosen)
    css_select("[data-document=SRC-0903] a[href^='/documentos/']").map { it["href"] }.then do |links|
      assert_equal 1, links.uniq.size, "the title and the code"
      get links.first
    end

    assert_back documents_path(aba: "todos", **chosen)
    get css_select("a.tab").map { it["href"] }.find { it.include?("aba=resumo") }
    assert_select "a.tab-active", text: /Resumo/
    assert_back documents_path(aba: "todos", **chosen)

    get document_path("SRC-0903", lista: "todos")
    assert_back documents_path(aba: "todos")
    get document_path("SRC-0903")
    assert_back documents_path
    get document_path("SRC-0903", lista: "https://example.com", q: "obra")
    assert_back documents_path
    get "/documentos/SRC-0903?lista=todos&q=//example.com&host=example.com&script_name=//example.com&protocol=javascript&only_path=false&mostrar=100"
    assert_back documents_path(aba: "todos", q: "//example.com", mostrar: "100")
    get "/documentos/SRC-0903?lista[]=todos&q[a]=b&tipo[]=x"
    assert_back documents_path
  end

  test "says in the reader every place that has the document, that it is one, and which file it is" do
    get dev_session_path
    get document_path("SRC-0901")

    assert_select "[data-places] h2", text: "Aparece em 5 lugares, e é um documento só"
    assert_equal({ "Dezembro de 2026" => "periodo=2026-12", "Reuniões" => "tipo=meetings", projects(:reforma).title => "projeto=PROJ-91", "Caio-demo" => "pessoa=caio-demo",
      "Marina-demo" => "pessoa=marina-demo" }, css_select("[data-places] a").to_h { [ it.text.strip, it["href"].split("&").last ] })
    css_select("[data-places] a").each do |place|
      get place["href"]
      assert_includes codes, "SRC-0901", place.text
      assert_equal 1, codes.count("SRC-0901")
    end

    get document_path("SRC-0904")
    assert_equal [ "Dezembro de 2026", "Slack", "Sem projeto", "Sem pessoa ligada" ], css_select("[data-places] a").map { it.text.strip }
  end

  test "names the folder of the month it arrived in, which its own month may not be" do
    original = travel_to(Time.utc(2026, 11, 20, 15)) { capture("ata", filename: "ata da obra.md", kind: "meetings") }
    acting_as(:agent) { Artifact.write(original:, kind: "reuniao", title: "Ata", occurred_on: Date.new(2026, 10, 2), prov: "observado", source: original.code) }
    get dev_session_path
    get document_path(original.code)

    assert_select "[data-places] a", text: "Outubro de 2026"
    assert_select "[data-one-file]", text: "No computador há um arquivo só, na pasta do mês em que ele chegou (2026 › 11 › meetings): ata da obra.md"

    File.delete(Original::InFolder.new(original).path)
    get document_path(original.code)
    assert_select "[data-one-file]", text: "O arquivo não está mais no lugar dele. Ficava em 2026 › 11 › meetings, com o nome ata da obra.md."
  end

  private
    def find_documents(**chosen)
      get dev_session_path
      get documents_path(aba: "todos", **chosen)
      assert_response :success
      assert_no_broken_text
    end

    def assert_back(path)
      back = css_select("main a").find { it.text == "← Documentos" }["href"]
      assert_equal [ URI(path).path, Rack::Utils.parse_query(URI(path).query) ], [ URI(back).path, Rack::Utils.parse_query(URI(back).query) ]
      assert back.start_with?("/documentos"), back
    end

    def codes = css_select("[data-originals] [data-document]").map { it["data-document"] }

    def total = css_select("[data-originals-total]").text.squish

    def capture(content, filename:, **options)
      acting_as(:owner) { Original.capture(io: StringIO.new(content), filename:, **options) }
    end
end
