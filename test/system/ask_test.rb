require "application_system_test_case"

# /ask as a conversation in the browser (P5-05, O-02, P-08, P-14; the owner's pick B of `perguntar`): ⌘K › Perguntar
# ao Brain opens the panel over the page, a question and a follow-up stay in one thread with each answer labelled by
# leg and source, and a session is reopened, renamed and deleted with Conversa apagada · Desfazer.
class AskTest < ApplicationSystemTestCase
  include MachineZone, AskPanel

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
    open_panel_on conversations(:agente)
    within("dialog#ask[open]") do
      within("article[data-turn='1'] section[data-leg=record]") { click_on "TASK-0908" }
    end

    assert_current_path "/tarefas/TASK-0908"
    assert_selector "main h1", text: "Fechar o cardápio de Natal"
    assert_no_selector "dialog#ask[open]"
    assert_no_text "Content missing"
  end

  test "reopens a session from Sessões, renames it, and deletes it with Desfazer" do
    open_panel_on conversations(:forno) do
      assert_selector "li#conversation_9102", text: "aberta por claude-code"
    end

    within "dialog#ask[open]" do
      assert_selector "article[data-turn]", count: 2
      loading_the_panel { click_on "Renomear" }
      field = find_field("Título da sessão", with: "Quando o forno a lenha foi conferido?")
      page.execute_script("arguments[0].value = ''", field)
      field.send_keys "Forno da reforma"
      loading_the_panel { click_on "Salvar" }
      assert_selector "[data-conversation-title]", text: "Forno da reforma"

      loading_the_panel { click_on "Apagar" }
      assert_text "Suas conversas com o Brain ficam guardadas aqui"
      assert_no_selector "li#conversation_9101"
    end
    within("#toasts") { assert_selector ".alert", text: /Conversa apagada.*Desfazer/m }
    assert conversations(:forno).reload.discarded?
    assert_equal "Forno da reforma", conversations(:forno).title
  end

  # #338: the panel focused its question box on every frame load, so once Renomear's form had loaded, the title the
  # owner was typing went on in the question box ("Forno da" kept, "reforma" lost).
  test "keeps the focus in the title field once Renomear's form has loaded, by its button and by r" do
    open_panel_on conversations(:forno)
    loading_the_panel { click_on "Renomear" }
    assert_equal "title", page.evaluate_script("document.activeElement.name")

    loading_the_panel { click_on "Cancelar" }
    assert_equal "question", page.evaluate_script("document.activeElement.name"), "with no field of its own, the question box"
    find("dialog#ask h2").click
    loading_the_panel { press "r" }
    assert_equal "title", page.evaluate_script("document.activeElement.name")
  end

  test "leaves no key of the panel's behind once it is closed" do
    open_panel_on conversations(:forno)
    within("dialog#ask[open]") { assert_selector "button[aria-keyshortcuts=x]" }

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

  # The panel's helpers (opening it on a session, waiting for a load of its frame, pressing keys) are AskPanel's, shared
  # with Refletir's tests below.
end

# Refletir in the panel (P5-07b, spec/05 §6), on the fake Hindsight in full mode: the composer's second submit, by its
# button and by its key f, each a turn labelled [memória] with the note to confirm in the document before stating it;
# the thread then goes on with a recall, and the page under the panel stays.
class AskReflectTest < ApplicationSystemTestCase
  include MachineZone, AskPanel, FullMemory

  setup do
    reduce_motion
    full_memory
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "reflects by the button and by f, each a turn labelled [memória] with its note, and goes on with a recall" do
    visit "/tarefas"
    find("main h1").click
    open_panel_with "o forno a lenha foi conferido?"

    within("dialog#ask[open]") do
      assert_selector "button[type=submit][name=reflect][aria-keyshortcuts=f]", text: "Refletir", count: 1
      assert_selector "button[data-command=conversation-ask][aria-keyshortcuts='Meta+Enter Control+Enter']", text: "Perguntar"
      assert_text "Refletir: o modelo de IA da memória escreve a resposta"
      assert_no_axe_violations
      click_on "Refletir"

      assert_selector "article[data-turn='1'] [data-answer=reflection][data-state=answered]" do
        assert_selector ".badge", text: "[memória]"
        assert_text "conferiu o forno a lenha"
        assert_text "Confirme no documento antes de afirmar"
      end
      assert_no_selector "article[data-turn] section[data-leg]"
      assert_selector "article[data-turn='1'] .chat-bubble", text: "o forno a lenha foi conferido?"

      # f presses Refletir only outside the box, where letters go to the page: the box takes them as the question.
      fill_in "Pergunta", with: "e o forno a lenha foi conferido?"
      find("dialog#ask h2").click
      loading_the_panel { press "f" }
      assert_selector "article[data-turn='2'] [data-answer=reflection][data-state=answered]", text: /conferiu o forno/
      assert_no_selector "article[data-turn='2'] section[data-leg=record]"

      fill_in "Pergunta", with: "e a DEC-0902?"
      click_on "Perguntar"
      assert_selector "article[data-turn='3'] section[data-leg=record] li[data-part=DEC-0902] .badge", text: "[observado]"
    end
    assert_equal "/tarefas", current_path, "the page under the panel stays"
    kinds = Conversation.order(:id).last.turns.map { it.answer["kind"] || "recall" }
    assert_equal [ "reflection", "reflection", "recall" ], kinds
  end

  test "says Não consta and the server down as the answer, with no text" do
    open_panel_with "qual cor preferida tem gato vizinho?"
    within("dialog#ask[open]") do
      click_on "Refletir"
      assert_selector "article[data-turn='1'] [data-answer=reflection][data-state=empty]" do
        assert_text "Não consta."
        assert_no_selector "[data-reflection-text]"
      end

      stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_raise(Errno::ECONNREFUSED)
      fill_in "Pergunta", with: "e o forno?"
      click_on "Refletir"
      assert_selector "article[data-turn='2'] [data-answer=reflection][data-state=unavailable]", text: "O servidor de memória não respondeu."
    end
  end

  # Pitfall 54: the reflection's code chips are links inside turbo-frame#ask_panel, so each leaves the frame as the
  # page (`_top`, as the recall answer's do), and the test clicks one: asserting the link exists is not enough.
  test "renders a kept reflection when the session is reopened, with its text escaped, and its code opens the record" do
    acting_as(:owner) do
      stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect")
        .to_return(body: { text: "Pelo que a memória guarda: <script>alert(1)</script>\n\n- TASK-0908 está atrasada" }.to_json)
      Conversation.reflect("o que está atrasado?")
    end

    visit "/tarefas"
    find("main h1").click
    open_panel_on(Conversation.order(:id).last)
    within("dialog#ask[open]") do
      assert_selector "article[data-turn='1'] [data-answer=reflection][data-state=answered] [data-agent-text]" do
        assert_selector "li a.b-code[href='/tarefas/TASK-0908']", text: "TASK-0908"
        assert_no_selector "script"
        assert_text "<script>alert(1)</script>"
      end
      click_on "TASK-0908"
    end

    assert_current_path "/tarefas/TASK-0908"
    assert_selector "main h1", text: "Fechar o cardápio de Natal"
    assert_no_selector "dialog#ask[open]"
    assert_no_text "Content missing"
  end
end

# The panel at a phone's width (E-21): Refletir stays beside Perguntar as a control for the finger (the keys are off
# below 900 px), the answer reads the same, and nothing runs off the side.
class AskReflectMobileTest < MobileSystemTestCase
  include MachineZone, FullMemory

  setup do
    reduce_motion
    full_memory
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
    visit dev_session_path
    assert_selector "h1", text: "Início"
  end

  test "offers Refletir beside Perguntar with no key, and answers in the same panel" do
    visit new_conversation_path
    assert_selector "h1", text: "Perguntar ao Brain"
    assert_selector "form button[name=reflect]", text: "Refletir"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"

    fill_in "Pergunta", with: "o forno a lenha foi conferido?"
    click_on "Refletir"
    assert_selector "article[data-turn='1'] [data-answer=reflection][data-state=answered]", text: "Confirme no documento antes de afirmar"
    assert_selector ".badge", text: "[memória]"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390, "nothing runs off the side"
    assert_no_axe_violations
  end
end
