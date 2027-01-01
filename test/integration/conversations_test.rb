require "test_helper"

# /ask as a conversation through its faces (P5-05, O-02, P-08, P-14, P-15): the panel's pages and frame, the JSON face
# and /mcp. The same thread continues by id from the panel and from an agent; rename and delete are the owner's; the
# deleted conversation offers Desfazer; no question reaches the log. Refletir (P5-07b) asks the memory's reflection as a
# turn of the same thread, on the fake Hindsight in full mode.
class ConversationsTest < ActionDispatch::IntegrationTest
  include McpCalls, MachineZone, TaskTestHelper, FullMemory

  setup { BrainMcp::Endpoint.reset! }

  test "asks in a new conversation and follows up in the same thread, each answer labelled by leg and source" do
    get dev_session_path

    post conversations_path, params: { question: "o que está atrasado?" }
    conversation = Conversation.order(:id).last
    assert_redirected_to conversation_path(conversation, anchor: "conversation_turn_#{conversation.turns.sole.id}")

    post conversations_path, params: { question: "e a DEC-0902?", conversation: conversation.id }
    get conversation_path(conversation)

    assert_response :success
    assert_select "h1", "Perguntar ao Brain"
    assert_select "article[data-turn]", count: 2
    assert_select "article[data-turn='1'] .chat-bubble", "o que está atrasado?"
    assert_select "article[data-turn='1'] section[data-leg=record] li[data-part=TASK-0908]" do
      assert_select "a.b-code[href='/tarefas/TASK-0908'][data-turbo-frame=_top]", "TASK-0908"
      assert_select ".badge", "[declarado]"
    end
    assert_select "article[data-turn='2'] section[data-leg=record] li[data-part=DEC-0902] .badge", "[observado]"
    assert_select "article[data-turn='1'] section[data-leg=memory] p", /Não consultada|Não consta|desligada/
    assert_select "section[data-leg=knowledge]", count: 2
  end

  test "says Não consta when nothing with a source answers" do
    get dev_session_path
    post conversations_path, params: { question: "qual a cor preferida do gato do vizinho?" }
    follow_redirect!

    assert_select "[data-answer=none]", /Não consta\./
  end

  test "renders the panel inside its frame, with the keys on its controls, and the sessions with the agent's mark" do
    get dev_session_path
    get conversation_path(conversations(:forno)), headers: { "Turbo-Frame" => "ask_panel" }

    assert_select "turbo-frame#ask_panel" do
      assert_select "a[aria-keyshortcuts=s]", "Sessões"
      assert_select "a[aria-keyshortcuts=n]", "Nova conversa"
      assert_select "a[aria-keyshortcuts=r]", "Renomear"
      assert_select "button[aria-keyshortcuts=x]", "Apagar"
      assert_select "button[data-action='ask#close']"
      assert_select "input[name=conversation][value='9101']"
      assert_select "[data-part=DEC-0901] .badge", /substituído por DEC-0902/
    end

    get conversations_path, headers: { "Turbo-Frame" => "ask_panel" }
    assert_select "turbo-frame#ask_panel li#conversation_9102", /aberta por claude-code/
    assert_select "turbo-frame#ask_panel li#conversation_9101", /2 perguntas/
  end

  test "escapes the text of questions, answers and titles" do
    acting_as(:agent) { conversations(:agente).turns.first.update!(question: "<script>alert(1)</script>") }
    get dev_session_path
    get conversation_path(conversations(:agente))

    assert_select "script", text: /alert\(1\)/, count: 0
    assert_includes response.body, "&lt;script&gt;alert(1)&lt;/script&gt;"
  end

  test "renames a session, with Desfazer in the toast" do
    get dev_session_path
    patch conversation_path(conversations(:forno)), params: { title: "Forno da reforma" }

    assert_redirected_to conversation_path(conversations(:forno))
    assert_equal "Forno da reforma", conversations(:forno).reload.title
    follow_redirect!
    assert_select "#toasts .alert", /Conversa renomeada/ do
      assert_select "button[aria-keyshortcuts='Meta+z Control+z'], button[data-command=undo]", "Desfazer"
    end
  end

  test "deletes a session with Conversa apagada · Desfazer, inside the panel's frame too" do
    get dev_session_path
    delete conversation_path(conversations(:forno))
    assert_redirected_to conversations_path

    get conversations_path, headers: { "Turbo-Frame" => "ask_panel" }
    assert_select "turbo-frame#ask_panel turbo-stream[action=append][target=toasts] template" do |template|
      assert_match(/Conversa apagada/, template.to_s)
      assert_match(/Desfazer/, template.to_s)
    end
    assert conversations(:forno).reload.discarded?
    get conversation_path(conversations(:forno))
    assert_response :not_found
  end

  test "lets an agent ask and continue the owner's thread by its id over MCP, and refuses it rename and delete" do
    token = mcp_token(:write)

    body, error = mcp_call("brain_memory", { action: "ask", params: { question: "e a DEC-0902?", conversation: 9101 } }, token:)
    assert_not error, body.inspect
    assert_equal [ 9101, 3 ], [ body.dig("data", "conversation", "id"), body.dig("data", "turn", "position") ]
    assert_equal [ "DEC-0902" ], body.dig("data", "turn", "answer", "parts").map { it["code"] }
    assert_equal [ "agent", "Codex" ], conversations(:forno).turns.last.values_at(:presence, :actor_name)

    body, error = mcp_call("brain_memory", { action: "ask", params: { question: "e o forno a lenha?" } }, token:)
    assert_not error
    opened = Conversation.find(body.dig("data", "conversation", "id"))
    assert_equal "agent", opened.presence

    body, error = mcp_call("brain_memory", { action: "ask", params: { question: "e depois?", conversation: opened.id } }, token:)
    assert_equal [ false, 2 ], [ error, body.dig("data", "turn", "position") ]

    body, error = mcp_call("brain_memory", { action: "conversations_list", params: {} }, token: mcp_token(:read))
    assert_not error
    assert_includes body.dig("data", "conversations").map { it["id"] }, opened.id

    [ [ "conversation_rename", { id: 9101, title: "Do agente" } ], [ "conversation_delete", { id: 9101 } ] ].each do |action, params|
      body, error = mcp_call("brain_memory", { action:, params: }, token:)
      assert error, action
      assert_equal "gate_required", body.dig("error", "code"), action
    end
    assert_equal [ "Quando o forno a lenha foi conferido?", nil ], conversations(:forno).reload.values_at(:title, :discarded_at)
  end

  test "lets the owner's relay rename and delete, and refuses an unattended run" do
    body, error = mcp_call("brain_memory", { action: "conversation_rename", params: { id: 9102, title: "Atrasos" }, quote: "renomeia para Atrasos" }, token: mcp_token(:relay))
    assert_not error, body.inspect
    assert_equal "Atrasos", conversations(:agente).reload.title
    assert_nil Event.where(action: "conversation_renamed").last.quote, "the quote repeats the conversation's words: never kept"

    patch conversation_path(9101, format: :json), params: { title: "x" }.to_json,
      headers: { "Authorization" => "Bearer #{mcp_token(:unattended)}", "Content-Type" => "application/json" }
    assert_response :forbidden
  end

  test "refuses a follow-up of a deleted or unknown conversation, and a question too long" do
    token = mcp_token(:write)
    acting_as(:owner) { conversations(:forno).discard }

    [ 9101, 999_999 ].each do |id|
      body, error = mcp_call("brain_memory", { action: "ask", params: { question: "e agora?", conversation: id } }, token:)
      assert error
      assert_equal "not_found", body.dig("error", "code")
    end
    body, error = mcp_call("brain_memory", { action: "ask", params: { question: "x" * (Memory::QUESTION_MAX + 1) } }, token:)
    assert_equal [ true, "usage" ], [ error, body.dig("error", "code") ]
  end

  # Refletir in the panel (P5-07b, spec/05 §6): the composer's second submit, shown in full mode on a provider that
  # reflects only; the turn carries the label, the note and the state, in the panel's frame as on the page.
  test "shows Refletir only in full mode, and keeps a reflection as a turn labelled [memória] with its note" do
    get dev_session_path
    get new_conversation_path
    assert_select "form button[type=submit][data-command=conversation-ask][aria-keyshortcuts='Meta+Enter Control+Enter']", "Perguntar"
    assert_select "form button[name=reflect]", count: 0 # outside full mode, the composer is as P5-05 built it
    assert_select "p", text: /memória: sem provedor ligado/, count: 1

    extensions(:hindsight).update!(enabled: true)
    { { "checked_at" => Time.current.iso8601 } => "ligada", { "problem" => "server_stopped" } => "não responde", {} => "não conferida" }.each do |watch, words|
      Memory::Runtime.new.state.update(watch:)
      get new_conversation_path
      assert_select "[data-panel-foot]", text: /registros: sempre · memória: #{words} · cada parte/, count: 1
    end

    full_memory
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
    get new_conversation_path
    assert_select "form button[type=submit][aria-keyshortcuts='Meta+Enter Control+Enter']", "Perguntar"
    assert_select "form button[type=submit][name=reflect][value=true][aria-keyshortcuts=f][data-command=conversation-reflect]", "Refletir"
    assert_select "[data-panel-foot]", text: /memória: não conferida · .*Refletir: o modelo de IA da memória escreve a resposta/

    post conversations_path, params: { question: "o forno a lenha foi conferido?", reflect: "true" }
    conversation = Conversation.order(:id).last
    assert_redirected_to conversation_path(conversation, anchor: "conversation_turn_#{conversation.turns.sole.id}")
    get conversation_path(conversation)
    assert_select "article[data-turn='1'] [data-answer=reflection][data-state=answered]" do
      assert_select ".badge", "[memória]"
      assert_select "[data-agent-text]", /conferiu o forno a lenha/
      assert_select "p", "Resposta escrita pelo modelo de IA da memória com o que o banco guarda: é pista, não fato. Confirme no documento antes de afirmar."
      assert_select "section[data-leg]", count: 0
    end

    post conversations_path, params: { question: "qual cor preferida tem gato vizinho?", reflect: "true", conversation: conversation.id }
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_raise(Errno::ECONNREFUSED)
    post conversations_path, params: { question: "e o fermento?", reflect: "true", conversation: conversation.id }
    get conversation_path(conversation)
    assert_select "article[data-turn='2'] [data-answer=reflection][data-state=empty]" do
      assert_select "p.font-semibold", "Não consta."
      assert_select "p.text-muted", "A memória não tem o que responder a isso."
    end
    assert_select "article[data-turn='3'] [data-answer=reflection][data-state=unavailable]" do
      assert_select "p.font-semibold", "O servidor de memória não respondeu."
      assert_select "p.text-muted", /A busca e o dossiê ainda respondem pelos registros/
    end
    assert_select "article[data-turn] [data-reflection-text]", count: 1 # only the answer that came has a text
  end

  test "renders a reflection inside the panel's frame, with the texts read together" do
    full_memory
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
    frame = { "Turbo-Frame" => "ask_panel" }
    get dev_session_path

    post conversations_path, params: { question: "o forno a lenha foi conferido?", reflect: "true" }, headers: frame
    conversation = Conversation.order(:id).last
    follow_redirect! headers: frame
    assert_response :success
    assert_select "turbo-frame#ask_panel article[data-turn='1'] [data-answer=reflection][data-state=answered] [data-agent-text]", /conferiu o forno a lenha/
    assert_select "turbo-frame#ask_panel form button[name=reflect][aria-keyshortcuts=f]", "Refletir"
    assert_select "turbo-frame#ask_panel input[name=conversation][value='#{conversation.id}']"

    get edit_conversation_path(conversation), headers: frame
    assert_select "turbo-frame#ask_panel [data-answer=reflection][data-state=answered] [data-agent-text]", /conferiu o forno/
    assert_select "turbo-frame#ask_panel input[name=title]"
  end

  test "refuses a Refletir outside full mode inside the panel's frame, sending nothing" do
    get dev_session_path
    frame = { "Turbo-Frame" => "ask_panel" }
    egress = EgressEntry.count

    post conversations_path, params: { question: "o forno?", reflect: "true" }, headers: frame
    assert_redirected_to new_conversation_path
    follow_redirect! headers: frame
    assert_refused_in_panel "modo completo"
    assert_equal egress, EgressEntry.count
    assert_equal 3, ConversationTurn.count, "no turn was written"
    assert_select "turbo-frame#ask_panel button[name=reflect]", count: 0
  end

  test "judges a reflect like any param: a truthy string, or one on a blank question, is refused" do
    full_memory
    get dev_session_path

    [ [ { question: "o forno?", reflect: "yes" }, :bad_request ], [ { question: "   ", reflect: true }, :unprocessable_content ],
      [ { question: "o forno?", reflct: true }, :bad_request ] ].each do |params, status|
      post conversations_path(format: :json), params: params.to_json, headers: json_auth(mcp_token(:write))
      assert_response status, params.inspect
    end
    assert_equal 3, ConversationTurn.count
  end

  test "lets an agent ask a reflection over /mcp and the JSON face, the same turn and summary" do
    full_memory
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
    token = mcp_token(:write)

    body, error = mcp_call("brain_memory", { action: "ask", params: { question: "o forno a lenha foi conferido?", reflect: true } }, token:)
    assert_not error, body.inspect
    assert_equal [ "reflection", "answered", "[memória]" ], body.dig("data", "turn", "answer").values_at("kind", "state", "label")
    assert_equal "Reflexão da memória [memória]: confirme no documento antes de afirmar.", body["summary"]
    conversation = Conversation.find(body.dig("data", "conversation", "id"))
    assert_equal [ "agent", "Codex" ], conversation.reload.turns.sole.values_at(:presence, :actor_name)

    post conversations_path(format: :json), params: { question: "qual cor preferida tem gato vizinho?", reflect: true, conversation: conversation.id }.to_json,
      headers: json_auth(token)
    assert_response :success
    assert_equal [ "empty", "Não consta: a memória não tem o que responder a isso." ],
      [ response.parsed_body.dig("data", "turn", "answer", "state"), response.parsed_body["summary"] ]
    assert_equal 2, conversation.reload.turns.count
  end

  test "keeps the question and the title out of the log" do
    log = logging(:debug) do
      get dev_session_path
      post conversations_path, params: { question: "segredo-demo do forno a lenha" }
      patch conversation_path(Conversation.order(:id).last), params: { title: "título-secreto-demo" }
      mcp_call("brain_memory", { action: "ask", params: { question: "outro-segredo-demo" } }, token: mcp_token(:write))
      # A relay's quote repeats the owner's question in his own words (P-14).
      _, error = mcp_call("brain_memory", { action: "ask", params: { question: "pergunta-do-relay-demo" }, quote: "citação-segredo-demo do forno" },
        token: mcp_token(:relay))
      assert_not error
    end

    assert_match(/\[FILTERED\]/, log)
    [ "segredo-demo", "título-secreto-demo", "outro-segredo-demo", "pergunta-do-relay-demo", "citação-segredo-demo" ].each { assert_not_includes log, it }
  end

  test "keeps a refused write inside the panel's frame, with the reason in a toast" do
    get dev_session_path
    frame = { "Turbo-Frame" => "ask_panel" }

    post conversations_path, params: { question: "   " }, headers: frame
    assert_redirected_to new_conversation_path
    follow_redirect! headers: frame
    assert_refused_in_panel "escreva a pergunta"

    patch conversation_path(9101), params: { title: "   " }, headers: frame
    assert_redirected_to edit_conversation_path(9101)
    follow_redirect! headers: frame
    assert_refused_in_panel "Título"
    assert_equal "Quando o forno a lenha foi conferido?", conversations(:forno).reload.title

    acting_as(:owner) { conversations(:forno).discard }
    post conversations_path, params: { question: "e agora?", conversation: 9101 }, headers: frame
    assert_redirected_to new_conversation_path
    follow_redirect! headers: frame
    assert_refused_in_panel "essa conversa não existe mais"

    delete conversation_path(9101), headers: frame
    assert_redirected_to conversations_path
  end

  # At the level production logs at. At debug, which only development uses, the search's own SQL carries the terms
  # (ADR-0015 item 3).
  test "keeps the text typed in ⌘K out of the request line and the params" do
    log = logging(:info) do
      get dev_session_path
      get jump_path(q: "jump-segredo-demo do forno")
    end

    assert_equal [ "/ir-para?q=[FILTERED]", { "q" => "[FILTERED]" } ], [ request.filtered_path, request.filtered_parameters.slice("q") ]
    assert_match %r{Started GET "/ir-para\?q=\[FILTERED\]"}, log
    assert_match(/Parameters: \{"q"\s*=>\s*"\[FILTERED\]"\}/, log)
    assert_not_includes log, "jump-segredo-demo"
  end

  private
    def json_auth(token)
      { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    end

    def assert_refused_in_panel(reason)
      assert_response :success
      assert_select "turbo-frame#ask_panel turbo-stream[action=append][target=toasts] template" do |template|
        assert_match reason, template.to_s
        assert_no_match(/conversation_[a-z]+:/, template.to_s, "the refusal speaks the owner's words, not an event's name")
      end
    end

    # What the app logs while the block runs: the request lines, the controllers' and Active Record's.
    def logging(level)
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = level }
      loggers = [ ActionController::Base, ActiveRecord::Base ].to_h { [ it, it.logger ] }
      loggers.each_key { it.logger = logger }
      Rails.logger.broadcast_to(logger)
      yield
      io.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
      loggers&.each { |owner, original| owner.logger = original }
    end
end
