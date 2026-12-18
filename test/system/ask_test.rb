require "application_system_test_case"

# /ask as a conversation in the browser (P5-05, O-02, P-08, P-14; the owner's pick B of `perguntar`): ⌘K › Perguntar
# ao Brain opens the panel over the page, a question and a follow-up stay in one thread with each answer labelled by
# leg and source, and a session is reopened, renamed and deleted with Conversa apagada · Desfazer.
class AskTest < ApplicationSystemTestCase
  include MachineZone

  setup do
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    find("main h1").click
  end

  test "asks from ⌘K over the page, follows up in the same thread, and labels each answer by leg and source" do
    visit "/tarefas"
    find("main h1").click
    press :control, "k"
    find("#jump-query").send_keys "o que está atrasado?"
    within("dialog#jump") { click_on "Perguntar ao Brain: “o que está atrasado?”" }

    within "dialog#ask[open]" do
      assert_field "Pergunta", with: "o que está atrasado?"
      find_field("Pergunta").send_keys :enter

      assert_selector "article[data-turn='1'] .chat-bubble", text: "o que está atrasado?"
      within("article[data-turn='1'] section[data-leg=record]") do
        assert_text(/Registros/i)
        assert_selector "a.b-code", text: "TASK-0908"
        assert_selector ".badge", text: "[declarado]"
      end
      assert_selector "article[data-turn='1'] section[data-leg=memory]", text: /Memória/i
      assert_selector "article[data-turn='1'] section[data-leg=knowledge]", text: /Conhecimento/i

      fill_in "Pergunta", with: "e a DEC-0902?"
      click_on "Perguntar"
      assert_selector "article[data-turn]", count: 2
      assert_selector "article[data-turn='2'] section[data-leg=record] li[data-part=DEC-0902] .badge", text: "[observado]"
    end
    assert_equal "/tarefas", current_path, "the page under the panel stays"
    assert_equal 1, Conversation.count - 2
  end

  test "opens an answer's source from the panel as the page, not inside the panel" do
    press :control, "k"
    within("dialog#jump") { click_on "Perguntar ao Brain…" }
    within("dialog#ask[open]") do
      click_on "Sessões"
      click_on "O que está atrasado na reforma?"
      within("article[data-turn='1'] section[data-leg=record]") { click_on "TASK-0908" }
    end

    assert_current_path "/tarefas/TASK-0908"
    assert_selector "main h1", text: "Fechar o cardápio de Natal"
    assert_no_selector "dialog#ask[open]"
    assert_no_text "Content missing"
  end

  test "reopens a session from Sessões, renames it, and deletes it with Desfazer" do
    press :control, "k"
    within("dialog#jump") { click_on "Perguntar ao Brain…" }

    within "dialog#ask[open]" do
      click_on "Sessões"
      within("li#conversation_9102") { assert_text "aberta por claude-code" }
      click_on "Quando o forno a lenha foi conferido?"

      assert_selector "article[data-turn]", count: 2
      click_on "Renomear"
      field = find_field("Título da sessão", with: "Quando o forno a lenha foi conferido?")
      page.execute_script("arguments[0].value = ''", field)
      field.send_keys "Forno da reforma"
      click_on "Salvar"
      assert_selector "[data-conversation-title]", text: "Forno da reforma"

      click_on "Apagar"
      assert_text "Suas conversas com o Brain ficam guardadas aqui"
      assert_no_selector "li#conversation_9101"
    end
    within("#toasts") { assert_selector ".alert", text: /Conversa apagada.*Desfazer/m }
    assert conversations(:forno).reload.discarded?
    assert_equal "Forno da reforma", conversations(:forno).title
  end

  test "leaves no key of the panel's behind once it is closed" do
    press :control, "k"
    within("dialog#jump") { click_on "Perguntar ao Brain…" }
    within("dialog#ask[open]") do
      click_on "Sessões"
      click_on "Quando o forno a lenha foi conferido?"
      assert_selector "button[aria-keyshortcuts=x]"
    end

    # The native close, as Esc and the backdrop do it, without the panel's own Fechar.
    page.execute_script("document.querySelector('dialog#ask').close()")
    assert_no_selector "dialog#ask[open]"
    assert_no_selector "dialog#ask [aria-keyshortcuts]", visible: :all
    # The keys reach the document as the hotkeys listen for them, whatever holds the focus after the dialog closed.
    %w[ x r ].each { page.execute_script("document.dispatchEvent(new KeyboardEvent('keydown', { key: arguments[0], bubbles: true }))", it) }
    assert_not conversations(:forno).reload.discarded?
    assert_equal "Quando o forno a lenha foi conferido?", conversations(:forno).title
  end

  test "opens the sessions page on its own, with the keys on its controls" do
    visit "/perguntas/9101"
    assert_selector "h1", text: "Perguntar ao Brain"
    find("main h1").click
    press "s"
    assert_selector "li#conversation_9101", text: "2 perguntas"
    assert_equal "/perguntas", current_path
  end

  private
    def press(*keys)
      keyboard = page.driver.browser.action
      if keys.first.is_a?(Symbol) && keys.size > 1
        keyboard.key_down(keys.first).send_keys(*keys.drop(1)).key_up(keys.first).perform
      else
        keyboard.send_keys(*keys).perform
      end
    end
end
