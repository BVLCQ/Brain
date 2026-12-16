require "test_helper"

class EmptyStatesHelperTest < ActionView::TestCase
  test "says what is missing, then the next step in an element of its own" do
    html = Nokogiri::HTML5.fragment(empty_state("Nenhuma tarefa ainda.", "O agente cria tarefas quando lê reuniões."))

    assert_equal "Nenhuma tarefa ainda. O agente cria tarefas quando lê reuniões.", html.at("p[data-empty]").text
    assert_equal "O agente cria tarefas quando lê reuniões.", html.at("p[data-empty] span[data-next-step]").text
    assert_equal "text-sm text-muted", html.at("p")["class"]
  end

  test "takes its element, its classes and more data, and a link as the next step" do
    html = Nokogiri::HTML5.fragment(empty_state("Nada deste tipo.", link_to("Ver todos", "/documentos"), element: :div, class: nil, data: { kind: "nota" }))

    assert_nil html.at("div[data-empty][data-kind=nota]")["class"]
    assert_equal "/documentos", html.at("[data-next-step] a")["href"]
  end

  test "escapes the text it is given" do
    html = empty_state("<b>Nada</b>", "<i>passo</i>")

    assert_includes html, "&lt;b&gt;Nada&lt;/b&gt;"
    assert_includes html, "&lt;i&gt;passo&lt;/i&gt;"
  end
end
