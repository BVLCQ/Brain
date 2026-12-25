require "test_helper"

# The exported page (spec/06 §4): one file that opens with the network blocked, and in which no text is ever markup.
class Export::PageTest < ActiveSupport::TestCase
  include ExportDocuments

  setup { WebMock.disable_net_connect! }

  test "carries both themes in one file: the stylesheet, whole and once" do
    styles = page_of(hostile_document).css("style")

    assert_equal [ STYLESHEET.read ], styles.map(&:text)
    assert_match(/\[data-theme=brain\].*prefers-color-scheme:dark.*\[data-theme=brain-dark\]/m, styles.sole.text)
  end

  test "makes no request: nothing in it names another file, and its policy lets nothing else in" do
    page = page_of(hostile_document)

    assert_empty page.xpath("//@src | //@href | //@srcset | //@action | //@style | //@*[starts-with(name(), 'on')]")
    assert_empty page.css("link, base, iframe, object, embed, img, form, meta[http-equiv=refresh]")
    assert_no_match(/fetch|XMLHttpRequest|import\b|innerHTML|insertAdjacentHTML/, Export::Page::SCRIPT.read)
    assert_equal "default-src 'none'; style-src #{digest(page.at_css("style"))}; script-src #{digest(page.css("script").last)}; img-src data:; " \
      "base-uri 'none'; form-action 'none'", page.at_css("meta[http-equiv=Content-Security-Policy]")[:content]
    assert_not_requested :any, /.*/
  end

  test "escapes a title that carries markup, and every other text" do
    told = hostile_document
    page = page_of(told)
    list = told.sections.sole.blocks.second

    assert_equal [ told.title ] * 2, [ page.at_css("title").text, page.at_css("h1").text ]
    assert_equal [ told.sections.sole.heading, "Fontes" ], page.css("h2").map(&:text)
    assert_equal told.intro, page.at_css("header p.whitespace-pre-line").text
    assert_equal list.items, page.css("ul.list-disc li").map(&:text)
    assert_equal told.data["tables"].sole["rows"], page.css("tbody tr").map { |row| row.css("td").map(&:text) }
    assert_equal "TASK-0001 #{told.sources.sole.title}", page.at_css("[data-sources] li").text
  end

  test "escapes a script end in the data, which reads back whole" do
    told = hostile_document
    data, script = page_of(told).css("script").to_a

    assert_equal 2, html_of(told).scan(/<script/).size
    assert_equal told.data, JSON.parse(data.text)
    assert_equal "application/json", data[:type]
    assert_equal Export::Page::SCRIPT.read, script.text
  end

  test "gives each section a tab of its own, and a choice only to a table that has one" do
    page = page_of(document(sources: [ source("PROJ-91", "Reforma") ], sections: [
      section("A", table(%w[ Projeto Estado ], [ [ "Reforma", "ativo" ] ], filter: 1)), section("B", table(%w[ Dia ], [ [ "14/12" ] ])) ]))
    panels = page.css("[role=tabpanel]")

    assert_equal [ "A", "B", "Fontes" ], page.css("[role=tab]").map(&:text)
    assert_equal panels.map { it[:id] }, page.css("[role=tab]").map { it["aria-controls"] }
    assert_equal page.css("[role=tab]").map { it[:id] }, panels.map { it["aria-labelledby"] }
    assert_equal page.css("[id]").map { it[:id] }.uniq, page.css("[id]").map { it[:id] }
    assert_equal [ [ "Estado" ], [] ], page.css("[data-table]").map { |table| table.css("[data-choice]").map { it["aria-label"] } }
  end

  test "opens with nothing in it, in the page's language and with its day" do
    page = page_of(document)

    assert_equal "pt-BR", page.at_css("html")[:lang]
    assert_includes page.at_css("header").text, "Exportado em 14/12/2026."
    assert_empty page.css("section")
  end

  private
    def html_of(document) = Export::Page.new(document, stylesheet: STYLESHEET).to_html
    def page_of(document) = Nokogiri::HTML5(html_of(document), max_tree_depth: 100)
    def digest(node) = "'sha256-#{Digest::SHA256.base64digest(node.text)}'"
end
