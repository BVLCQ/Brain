require "test_helper"

# The one place that asks what a phone may press before it is drawn (ADR-0035 item 9).
class PhoneControlsHelperTest < ActionView::TestCase
  include Turbo::FramesHelper

  test "draws at the computer what it is asked to, with nothing asked of the door" do
    assert_match "/atividade", turbo_frame_tag("a", src: "/atividade")
    assert_match "/configuracoes", link_to("Configurações", "/configuracoes")
    assert_match "delete", button_to("Tirar", "/planejamento/GOAL-91", method: :delete)
  end

  test "draws at a phone what it may ask for, and leaves out the rest" do
    Current.set(presence: "owner", via: "phone") do
      assert_match 'src="/tarefas"', turbo_frame_tag("a", src: "/tarefas")
      assert_match "<turbo-frame", turbo_frame_tag("a") { "aqui" }
      assert_nil turbo_frame_tag("a", src: "/atividade")

      assert_match 'href="/tarefas?vista=lista"', link_to("Tarefas", "/tarefas?vista=lista")
      assert_match 'href="https://padaria-demo.example/"', link_to("O site", "https://padaria-demo.example/")
      assert_match 'href="#fim"', link_to("O fim", "#fim")
      assert_nil link_to("Abrir", "/configuracoes", class: "btn btn-sm")
      assert_equal "Privacidade no computador", Nokogiri::HTML5.fragment(link_to("Privacidade", "/configuracoes/privacidade", class: "link")).text
      assert_nil link_to("Tirar", "/tarefas/TASK-0901", data: { turbo_method: :delete }, class: "btn")

      assert_match "/tarefas/TASK-0901/reabertura", button_to("Reabrir", "/tarefas/TASK-0901/reabertura")
      assert_nil button_to("Tirar", "/planejamento/GOAL-91", method: :delete)
      assert_nil button_to("/revisao/PROP-0901/aceite") { "Aceitar" }

      assert_match "<form", form_with(url: "/tarefas") { "campo" }
      assert_equal "no computador", Nokogiri::HTML5.fragment(form_with(url: "/exportacoes") { "campo" }).text
    end
  end
end
