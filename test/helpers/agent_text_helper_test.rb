require "test_helper"

# agent_text prints an agent's text (E-22, M-06, U13): escaped by Rails, never marked safe, with only the markup it
# builds itself; tags link to the records the text names, three sections open and the rest behind "Mostrar tudo".
class AgentTextHelperTest < ActionView::TestCase
  include TaskTestHelper

  test "escapes the agent's markup, scripts and links, and builds only its own elements" do
    html = agent_text(AgentText.new(file_fixture("agent_text/untrusted.md").read))
    doc = parse(html)

    assert_empty doc.css("script, img, iframe, b, i, style, [onerror], [onclick], [href^='javascript']")
    assert_includes html, "&lt;script&gt;alert(&quot;brief&quot;)&lt;/script&gt;"
    assert_includes doc.text, "Bom dia, <b>equipe</b> & <img src=x onerror=alert(1)>"
    assert_includes doc.at_css("h3").text, "Hoje <i>em itálico</i>"
    assert_equal %w[ div section h3 ul li a span code br p ].sort, (doc.css("*").map(&:name).uniq - %w[ html body ]).sort
    assert_no_match(/[\e\a\u202e\u2028\u2029\u0085]/, html)
  end

  test "links only the codes that name records, with the record's title and status" do
    doc = parse(agent_text(AgentText.new(file_fixture("agent_text/untrusted.md").read)))

    assert_equal [ "/tarefas/TASK-0908", "/tarefas/TASK-0901", "/revisao/ASK-0901", "/planejamento/PROJ-92.2" ], doc.css("a.b-code").map { it["href"] }
    tag = doc.at_css("a[data-agent-tag='TASK-0908']")
    assert_equal "Fechar o cardápio de Natal · venceu há 2d", tag["title"]
    assert_equal "TASK-0908 · Fechar o cardápio de Natal · venceu há 2d", tag.text
    assert_equal "venceu há 2d", tag.next_element.text
    assert_includes doc.at_css("a[data-agent-tag='TASK-0908']").next_element["class"], "badge-error"
    assert_includes doc.text, "TASK-9999, que não existe"
    assert_nil doc.at_css("a[data-agent-tag='TASK-9999']")
  end

  test "prints a line with a code span left open as the agent wrote it" do
    doc = parse(agent_text(AgentText.new(file_fixture("agent_text/malformed.md").read)))
    items = doc.css("li").to_a

    assert_equal "`TASK-0908 sem fechar o código", items.first.text
    assert_empty items.first.css("a, code")
    assert_equal [ "código" ], items.second.css("code").map(&:text)
    assert_equal [ "/tarefas/TASK-0901" ], items.second.css("a").map { it["href"] }
    assert_equal [ "Hoje", "Amanhã" ], doc.css("h3").map(&:text)
  end

  test "opens three sections and puts the others behind Mostrar tudo" do
    body = (1..5).map { "## Seção #{it}\n- item #{it}" }.join("\n\n")
    doc = parse(agent_text(AgentText.new("Abertura.\n\n#{body}")))

    assert_equal "Abertura.", doc.at_css("[data-agent-text] > p").text
    assert_equal [ "Seção 1", "Seção 2", "Seção 3" ], doc.css("[data-agent-text] > section h3").map(&:text)
    more = doc.at_css("details[data-agent-text-more]")
    assert_equal "Mostrar tudo · 5 seções", more.at_css("summary span.group-open\\:hidden").text
    assert_equal [ "Seção 4", "Seção 5" ], more.css("section h3").map(&:text)
  end

  test "leaves out Mostrar tudo up to three sections" do
    doc = parse(agent_text(AgentText.new("## Um\n- a\n## Dois\n- b\n## Três\n- c")))

    assert_equal 3, doc.css("section").size
    assert_nil doc.at_css("details")
  end

  test "takes the section heading's level from the page" do
    assert_equal [ "Hoje" ], parse(agent_text(AgentText.new("## Hoje\n- a"), heading: :h4)).css("h4").map(&:text)
  end

  test "shows what a record's title hides, in its name too" do
    tasks(:forno).update_columns(title: "Forno\u0085\u202Enovo")
    link = parse(agent_text(AgentText.new("Ver TASK-0901."))).at_css("a")

    assert_no_match(/[\u0085\u202E]/, link.to_html)
    assert_match(/Forno.*novo/, link["title"])
  end

  private
    def parse(html)
      Nokogiri::HTML5.fragment(html)
    end
end
