require "test_helper"

# Revisão's writes (P3-08; D-08, D-09, G-08; spec/04 §5): answering, replying and discarding a question, accepting and
# rejecting a proposal, the batch accept, and a duplicate pair's merge or keep, on both faces and for every presence.
# The gates' own rows (refused without the gate, accepted with it) are in gates_test.rb; this holds what each write
# does beyond its gate.
class ReviewWritesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper

  # A Turbo form submit from Revisão, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/revisao" }.freeze
  JSON_HEADERS = { "Content-Type" => "application/json", "Accept" => "application/json" }.freeze
  UNICODE = "a farinha  do moinho  de \u0085sempre"

  # --- The batch accept (D-08) ---

  test "accepts N proposals in one batch: one event, one approval and one nonce each, through one dialog" do
    codes = open_proposals(3)
    sign_in_as_owner

    assert_no_difference [ -> { Event.where(action: "proposal_accepted").count }, -> { Approval.count } ] do
      post batch_acceptance_path, params: { codes: }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm][data-gate-command='review.accept_batch']" do
      assert_equal codes, css_select("input[type=hidden][name='codes[]']").map { it["value"] }
      assert_equal codes, css_select("input[name^='gate[tickets]']").map { it["name"][/\[([^\]]+)\]\z/, 1] }
      assert_select "input[name='gate[ticket]']", count: 0
      codes.each { |code| assert_select "[data-gate-preview]", text: /#{code} · Fechar TASK-090/ }
    end

    tickets = tickets_in
    assert_difference -> { Event.where(action: "proposal_accepted").count }, +3 do
      assert_difference -> { Approval.count }, +3 do
        post batch_acceptance_path, params: { codes:, gate: { tickets: } }, headers: PAGE
      end
    end

    assert_response :see_other
    assert_equal "3 propostas aceitas: #{codes.to_sentence}.", flash[:notice]
    approvals = Approval.last(3)
    assert_equal 3, approvals.map(&:nonce).uniq.size, "each item's approval has its own nonce"
    assert_equal codes.to_h { [ it, Gate.verifier.verified(tickets.fetch(it), purpose: :gate)["nonce"] ] },
      approvals.to_h { [ it.approvable.eventable.code, it.nonce ] }, "each item's approval approves its own event, with its own ticket's nonce"
    assert approvals.all? { [ it.presence, it.via, it.command ] == [ "owner", "ui", "review.accept_batch" ] }
    assert codes.all? { Proposal.find_by!(code: it).accepted? }
  end

  test "accepts each item alone: one refused (a closed task, a door, a question, a pair, an unknown code) takes nothing of the others" do
    good, closing = open_proposals(2)
    close_behind_the_queue(closing)
    codes = [ good, closing, "PROP-0904", "ASK-0901", "DUPE:TASK-0901:TASK-0902", "PROP-9999" ]
    sign_in_as_owner
    post batch_acceptance_path, params: { codes: }, headers: PAGE

    assert_difference -> { Event.where(action: "proposal_accepted").count }, +1 do
      assert_difference -> { Approval.count }, +1 do
        post batch_acceptance_path, params: { codes:, gate: { tickets: tickets_in } }, headers: PAGE
      end
    end

    assert Proposal.find_by!(code: good).accepted?
    assert Proposal.find_by!(code: closing).pending?, "the refused item stays in the queue as it was"
    assert Proposal.find_by!(code: "PROP-0904").pending?
    assert_match(/1 proposta aceita: #{good}\./, flash[:notice])
    assert_match(/#{closing} \(TASK-\d+ já está fechada\)/, flash[:alert])
    assert_match(/PROP-0904 \(portas externas não entram em aceite em lote/, flash[:alert])
    assert_match(/ASK-0901 \(este item exige decisão individual/, flash[:alert])
    assert_no_match(/proposal_accepted|review\.accept_batch/, flash[:alert], "no internal name on screen")
  end

  test "leaves a refused item's ticket unused, and refuses a replayed batch item by item" do
    good, closing = open_proposals(2)
    target = close_behind_the_queue(closing)
    sign_in_as_owner
    post batch_acceptance_path, params: { codes: [ good, closing ] }, headers: PAGE
    tickets = tickets_in

    post batch_acceptance_path, params: { codes: [ good, closing ], gate: { tickets: } }, headers: PAGE
    closing_nonce = Gate.verifier.verified(tickets[closing], purpose: :gate)["nonce"]
    assert_not Approval.exists?(nonce: closing_nonce), "the refused item's ticket is not consumed"

    target.update_column(:status, "aberta")
    # The accepted item put back as it was before, behind the queue: only its used ticket can refuse it now.
    acting_as(:owner) { Proposal.find_by!(code: good).target.reopen(reason: "fechei sem querer") }
    Proposal.find_by!(code: good).update_column(:status, "aberta")
    assert_no_difference [ -> { Approval.count }, -> { Event.where(action: "proposal_accepted").count } ] do
      post batch_acceptance_path, params: { codes: [ good ], gate: { tickets: } }, headers: PAGE
    end
    assert_match(/#{good} \(esta aprovação já foi usada/, flash[:alert])
    assert Proposal.find_by!(code: good).pending?, "the replayed item's acceptance is rolled back with its refusal"

    # Its dialog said it stays out, since its task was closed. The task is open again, so accepting it is another act: asked again.
    assert_no_difference -> { Approval.count } do
      post batch_acceptance_path, params: { codes: [ closing ], gate: { tickets: } }, headers: PAGE
    end
    assert_select "[data-gate-error]", text: /mudou depois que o portão abriu: #{closing}\./
    assert_select "[data-gate-preview]", text: /#{closing} · Fechar TASK-/
    assert_difference -> { Approval.count }, +1 do
      post batch_acceptance_path, params: { codes: [ closing ], gate: { tickets: tickets_in } }, headers: PAGE
    end
    assert Proposal.find_by!(code: closing).accepted?
  end

  test "refuses a ticket of another item: each ticket binds its own code" do
    first, second = open_proposals(2)
    sign_in_as_owner
    post batch_acceptance_path, params: { codes: [ first ] }, headers: PAGE
    ticket = tickets_in.fetch(first)

    assert_no_difference -> { Approval.count } do
      post batch_acceptance_path, params: { codes: [ second ], gate: { tickets: { second => ticket } } }, headers: PAGE
    end
    assert Proposal.find_by!(code: second).pending?
    assert_response :unprocessable_content
    assert_select "[data-gate-error]", text: /mudou depois que o portão abriu: #{second}\./
  end

  test "lets an agent relaying the owner's yes accept a batch, each item approved via cli with his words" do
    codes = open_proposals(2)

    assert_difference -> { Approval.where(via: "cli", quote: "ok").count }, +2 do
      token_post batch_acceptance_path, { codes:, quote: "ok" }, scopes: %w[ read write relay ]
    end
    assert_response :success
    assert_equal codes, response.parsed_body.dig("data", "accepted")
    assert_equal [], response.parsed_body.dig("data", "failed")
    assert_equal [ nil ], Approval.last(2).map(&:nonce).uniq
  end

  test "refuses the whole batch, writing nothing, to an agent alone, a relay that is not the owner's yes, and Auto-sync" do
    codes = open_proposals(2)

    [ [ %w[ read write ], "agent", {}, "gate_required" ], [ %w[ read write relay ], "agent", { quote: "pode aceitar" }, "gate_required" ],
      [ %w[ read write ], "unattended", {}, "forbidden_presence" ] ].each do |scopes, presence, extra, code|
      assert_no_difference [ -> { Event.count }, -> { Approval.count } ] do
        token_post batch_acceptance_path, { codes: }.merge(extra), scopes:, presence:
      end
      assert_equal code, response.parsed_body.dig("error", "code"), [ presence, extra ].inspect
      if presence == "agent" && extra.any?
        assert_equal "review.accept_batch: exige a resposta literal do dono ('ok' ou 'aprovo') — recebido 'pode aceitar'",
          response.parsed_body.dig("error", "message"), "the refusal names the act the relay would have carried"
      end
    end
  end

  test "refuses an empty batch before anything else, in the owner's words, and a batch over its limit" do
    sign_in_as_owner

    assert_no_difference -> { Event.count } do
      post batch_acceptance_path, params: {}, headers: PAGE
      post batch_acceptance_path, params: { codes: [ "", " " ] }, headers: PAGE
    end
    assert_response :see_other
    assert_equal "Marque ao menos uma proposta para aceitar em lote.", flash[:alert]

    token_post batch_acceptance_path, { codes: [], quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal [ "usage", "codes" ], response.parsed_body["error"].values_at("code", "field")

    token_post batch_acceptance_path, { codes: Array.new(51) { "PROP-#{9000 + it}" }, quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal "usage", response.parsed_body.dig("error", "code")

    token_post batch_acceptance_path, { codes: [ "PROP-#{"9" * 36}" ], quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal [ "usage", "codes/0" ], response.parsed_body["error"].values_at("code", "field"), "a code is at most 40 characters"
  end

  test "tells the owner a whole batch of expired tickets in a toast that names the first few, and the JSON face every one" do
    codes = acting_as(:agent) do
      Array.new(Reviews::BatchAcceptancesController::MAX_ITEMS) { Proposal.propose(kind: "outro", summary: "Ideia #{it} da padaria", **provenance_of(:agent)).code }
    end
    sign_in_as_owner
    post batch_acceptance_path, params: { codes: }, headers: PAGE
    tickets = tickets_in

    travel Gate::TICKET_TTL + 1.minute do
      assert_no_difference -> { Approval.count } do
        post batch_acceptance_path, params: { codes:, gate: { tickets: } }, headers: PAGE
      end
    end

    assert_response :see_other
    assert_nil flash[:notice]
    assert_match(/\AFicaram de fora 50 itens: #{codes.first} \(.+\); #{codes.second} \(.+\); #{codes.third} \(.+\) e mais 47\.\z/, flash[:alert])
    assert_match(/expirou/, flash[:alert])
    assert codes.all? { Proposal.find_by!(code: it).pending? }
    reset!

    unknown = Array.new(Reviews::BatchAcceptancesController::MAX_ITEMS) { "PROP-#{8000 + it}" }
    token_post batch_acceptance_path, { codes: unknown, quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal unknown, response.parsed_body.dig("data", "failed").map { it["code"] }
  end

  test "leaves a reestimate out of a batch: its new effort is given with it, alone" do
    sign_in_as_owner
    post batch_acceptance_path, params: { codes: %w[ PROP-0901 ] }, headers: PAGE

    assert_no_difference [ -> { Event.count }, -> { Approval.count } ] do
      post batch_acceptance_path, params: { codes: %w[ PROP-0901 ], gate: { tickets: tickets_in } }, headers: PAGE
    end
    assert proposals(:reestimar_forno_novo).reload.pending?
    assert_match(/PROP-0901 \(este item exige decisão individual/, flash[:alert])
  end

  # --- A proposal (accept, reject) ---

  test "refuses a reestimate's accept without its new effort, before the gate, on both faces" do
    sign_in_as_owner
    post proposal_acceptance_path("PROP-0901"), headers: PAGE
    assert_response :see_other
    assert_match(/diga o novo esforço/, flash[:alert])
    reset!

    token_post proposal_acceptance_path("PROP-0901"), { quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal [ "validation", "effort" ], response.parsed_body["error"].values_at("code", "field")
    assert proposals(:reestimar_forno_novo).reload.pending?
  end

  test "comes back to Revisão from the gate's dialog on a page of its own, never to the write's address" do
    get dev_session_path
    post proposal_acceptance_path("PROP-0902"), headers: { "Referer" => "http://127.0.0.1/revisao" }
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm]"

    post proposal_acceptance_path("PROP-0902"), params: { gate: { ticket: ticket_in } }, headers: { "Referer" => "http://127.0.0.1/revisao/PROP-0902/aceite" }
    assert_redirected_to "/revisao"
    follow_redirect!
    assert_response :success
    assert proposals(:vitrine_no_plano).reload.accepted?
  end

  test "accepts the open proposal in one click with the ticket its Aceitar carries, and records the approval" do
    sign_in_as_owner
    get reviews_path(item: "PROP-0902")
    form = css_select("form[action='/revisao/PROP-0902/aceite']").sole
    ticket = form.at_css("input[name='gate[ticket]']")["value"]

    assert_difference -> { Approval.where(command: "proposals.accept", via: "ui").count }, +1 do
      post proposal_acceptance_path("PROP-0902"), params: { gate: { ticket: } }, headers: PAGE
    end
    assert_response :see_other
    assert_equal "Proposta PROP-0902 aceita.", flash[:notice]
    assert Proposal.find_by!(code: "PROP-0902").accepted?
  end

  test "says a proposal that only records the yes changes nothing, wherever it is accepted, and leaves its task as it was" do
    update, other = acting_as(:agent) do
      [ Proposal.propose(kind: "atualizar-acao", target: tasks(:forno), summary: "Trocar o responsável pela limpeza", **provenance_of(:agent)),
        Proposal.propose(kind: "outro", summary: "Pensar num forno elétrico de reserva", **provenance_of(:agent)) ].map(&:code)
    end
    sign_in_as_owner

    get reviews_path(item: update)
    assert_select "li[aria-current=true][data-review=?] article[data-gate=record]", update do
      assert_select "p", text: /Se aceitar: registra o seu sim e nada muda agora; com ele, um agente pode fazer o que a proposta diz: Atualizar TASK-0901 \(“.+”\): “Trocar o responsável/
      assert_select "[data-gate-rule]", text: "Aceitar só registra o seu sim: nada muda agora."
    end
    ticket = css_select("form[action='/revisao/#{update}/aceite'] input[name='gate[ticket]']").sole["value"]

    post proposal_acceptance_path(other), headers: PAGE
    assert_select "[data-gate-preview]", text: /Se aceitar: registra o seu sim e nada muda agora; com ele, um agente pode fazer o que a proposta diz: “Pensar num forno/
    post batch_acceptance_path, params: { codes: [ update, other ] }, headers: PAGE
    [ update, other ].each { assert_select "[data-gate-preview]", text: /#{it} · registra o seu sim e nada muda agora/ }

    task = tasks(:forno).reload.attributes
    post proposal_acceptance_path(update), params: { gate: { ticket: } }, headers: PAGE
    assert Proposal.find_by!(code: update).accepted?
    assert_equal task, tasks(:forno).reload.attributes, "accepting it changes nothing on its task"
  end

  test "says in the batch's dialog which items it leaves out: a reestimate, and a proposal whose task closed" do
    good, closing = open_proposals(2)
    close_behind_the_queue(closing)
    sign_in_as_owner

    post batch_acceptance_path, params: { codes: [ good, closing, "PROP-0901" ] }, headers: PAGE
    assert_select "[data-gate-preview]", text: /#{good} · Fechar TASK-/
    assert_select "[data-gate-preview]", text: /#{closing} · TASK-\d+ já está fechada: fica de fora/
    assert_select "[data-gate-preview]", text: /PROP-0901 · este item exige decisão individual/
  end

  test "accepts a reestimate with the new effort through the dialog, which shows it" do
    sign_in_as_owner
    post proposal_acceptance_path("PROP-0901"), params: { effort: "2h" }, headers: PAGE

    assert_select "[data-gate-preview]", text: /Novo esforço: “2h”/
    post proposal_acceptance_path("PROP-0901"), params: { effort: "2h", gate: { ticket: ticket_in } }, headers: PAGE

    assert Proposal.find_by!(code: "PROP-0901").accepted?
    assert_equal 120, tasks(:forno_novo).reload.effort_minutes
  end

  test "never accepts a door, in a toast for the owner and as validation for an agent relaying him" do
    sign_in_as_owner

    assert_no_difference [ -> { Event.count }, -> { Approval.count } ] do
      post proposal_acceptance_path("PROP-0904"), headers: PAGE
    end
    assert_response :see_other
    assert_match(/PROP-0904 é uma porta/, flash[:alert])

    reset!
    token_post proposal_acceptance_path("PROP-0904"), { quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert Proposal.find_by!(code: "PROP-0904").pending?
  end

  test "says why an accept was refused in a toast, without the act's internal name" do
    acting_as(:owner) { tasks(:forno_novo).close(how: "chegou") }
    sign_in_as_owner
    post proposal_acceptance_path("PROP-0901"), params: { effort: "2h" }, headers: PAGE

    assert_response :see_other, "refused before the gate asks anything"
    assert_equal "TASK-0902 já está fechada", flash[:alert]
  end

  test "rejects with the reason the dialog asks, and Desfazer reopens the proposal" do
    sign_in_as_owner
    post proposal_rejection_path("PROP-0902"), headers: PAGE
    assert_select "dialog[data-gate=reason] textarea[name=reason][required]"

    post proposal_rejection_path("PROP-0902"), params: { reason: "a vitrine fica para 2027", gate: { ticket: ticket_in } }, headers: PAGE
    proposal = Proposal.find_by!(code: "PROP-0902")
    assert_equal [ "rejeitada", "a vitrine fica para 2027" ], [ proposal.status, proposal.reason ]
    assert_match(/rejeitada/, flash[:notice])
    assert flash[:undo].present?, "the toast offers Desfazer"

    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert proposal.reload.pending?
  end

  test "lets an agent relaying the owner reject with a reason, and refuses one without" do
    token_post proposal_rejection_path("PROP-0902"), { quote: "ok", reason: "   " }, scopes: %w[ read write relay ]
    assert_equal [ "gate_required", "reason" ], response.parsed_body["error"].values_at("code", "field")

    token_post proposal_rejection_path("PROP-0902"), { quote: "ok", reason: UNICODE }, scopes: %w[ read write relay ]
    assert_response :success
    assert_equal UNICODE, Proposal.find_by!(code: "PROP-0902").reason
  end

  # --- A question (answer, retract, reply, drop) ---

  test "answers in one click from the question's page, and Desfazer takes the answer back" do
    sign_in_as_owner
    get question_path("ASK-0901")
    ticket = css_select("li[data-option='outra pessoa'] input[name='gate[ticket]']").sole["value"]

    post question_answer_path("ASK-0901"), params: { answer: "outra pessoa", gate: { ticket: } }, headers: PAGE.merge("Referer" => "http://127.0.0.1/revisao/ASK-0901")
    question = Question.find_by!(code: "ASK-0901")
    assert_equal [ "respondida", "outra pessoa", false ], [ question.status, question.answer, question.free ]
    assert_redirected_to "http://127.0.0.1/revisao/ASK-0901"
    assert_equal "ASK-0901 respondida. O agente aplica a resposta e grava como aplicou.", flash[:notice]

    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert_equal [ "aberta", nil ], [ question.reload.status, question.answer ]
    assert Approval.where(command: "questions.answer").sole.withdrawn?, "the approval goes back with the answer"
  end

  test "refuses an option's ticket for another answer: the ticket binds the answer it shows" do
    sign_in_as_owner
    get question_path("ASK-0901")
    ticket = css_select("li[data-option='caio-demo'] input[name='gate[ticket]']").sole["value"]

    post question_answer_path("ASK-0901"), params: { answer: "não sei", gate: { ticket: } }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "[data-gate-preview]", text: /Resposta: “não sei”/
    assert Question.find_by!(code: "ASK-0901").pending?
  end

  test "takes a free answer in the owner's words through the dialog, unicode separators kept" do
    sign_in_as_owner
    post question_answer_path("ASK-0901"), params: { answer: UNICODE }, headers: PAGE
    assert_select "[data-gate-preview]", text: /Resposta: “a farinha/

    post question_answer_path("ASK-0901"), params: { answer: UNICODE, gate: { ticket: ticket_in } }, headers: PAGE
    question = Question.find_by!(code: "ASK-0901")
    assert_equal [ UNICODE, true ], [ question.answer, question.free ]
  end

  test "lets only the owner answer: an agent alone is sent to his gate, Auto-sync is refused, a relay answers" do
    token_post question_answer_path("ASK-0901"), { answer: "caio-demo" }, scopes: %w[ read write ]
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    token_post question_answer_path("ASK-0901"), { answer: "caio-demo" }, scopes: %w[ read write ], presence: "unattended"
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    assert Question.find_by!(code: "ASK-0901").pending?

    token_post question_answer_path("ASK-0901"), { answer: "caio-demo", quote: "ok" }, scopes: %w[ read write relay ]
    assert_response :success
    assert_equal({ "code" => "ASK-0901", "status" => "respondida", "answer" => "caio-demo", "free" => false }, response.parsed_body["data"])
  end

  test "refuses a blank answer, and an answer to a question that is no longer open" do
    token_post question_answer_path("ASK-0901"), { answer: "", quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal "validation", response.parsed_body.dig("error", "code")

    token_post question_answer_path("ASK-0903"), { answer: "sim", quote: "ok" }, scopes: %w[ read write relay ]
    assert_equal "validation", response.parsed_body.dig("error", "code")
  end

  test "takes the answer back with Desfazer a resposta and its reason, and refuses once the agent applied it" do
    sign_in_as_owner
    delete question_answer_path("ASK-0902"), headers: PAGE
    assert_select "dialog[data-gate=reason] form[action='/revisao/ASK-0902/resposta'] input[name=_method][value=delete]"

    delete question_answer_path("ASK-0902"), params: { reason: "respondi sem ler o teste", gate: { ticket: ticket_in } }, headers: PAGE
    assert Question.find_by!(code: "ASK-0902").pending?
    assert_equal "respondi sem ler o teste", Question.find_by!(code: "ASK-0902").events.where(action: "question_answer_retracted").sole.particulars["reason"]

    acting_as(:owner) { questions(:farinha_centeio).respond(answer: "integral") }
    acting_as(:agent) { questions(:farinha_centeio).apply(how: "o teste usa a integral", **provenance_of(:agent)) }
    token_post question_answer_path("ASK-0902"), { reason: "mudei de ideia", quote: "ok" }, scopes: %w[ read write relay ], method: :delete
    assert_equal "validation", response.parsed_body.dig("error", "code")
  end

  test "replies in the thread, signed by its side: the owner, an agent, and Auto-sync, which may reply but never answer" do
    sign_in_as_owner
    post question_messages_path("ASK-0901"), params: { body: "É o da reforma do salão." }, headers: PAGE
    assert_equal "Mensagem enviada ao agente em ASK-0901.", flash[:notice]
    assert_nil flash[:undo], "the thread is kept as it happened"
    reset!

    token_post question_messages_path("ASK-0901"), { body: "Então ligo ao caio-demo?", prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ]
    assert_equal "agent", response.parsed_body.dig("data", "author")
    token_post question_messages_path("ASK-0901"), { body: "Rodada da noite: ainda sem nome.", prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ], presence: "unattended"
    assert_response :success

    assert_equal %w[ agent owner agent agent ], Question.find_by!(code: "ASK-0901").messages.map(&:author)
    assert Question.find_by!(code: "ASK-0901").pending?
  end

  test "refuses an empty reply, and a reply on a thread that ended" do
    token_post question_messages_path("ASK-0901"), { body: "" }, scopes: %w[ read write ]
    assert_equal "validation", response.parsed_body.dig("error", "code")

    token_post question_messages_path("ASK-0903"), { body: "ainda?" }, scopes: %w[ read write ]
    assert_equal "validation", response.parsed_body.dig("error", "code")
  end

  test "discards with the reason the dialog asks, Desfazer brings the question back, and Auto-sync never discards" do
    token_post question_drop_path("ASK-0901"), { reason: "rodada da noite", prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ], presence: "unattended"
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    assert_equal({ "agent" => "allowed", "unattended" => "forbidden_presence" },
      Questions::DropsController.command_declarations.fetch("create").presence.slice("agent", "unattended"), "the catalog says what the model does")

    sign_in_as_owner
    post question_drop_path("ASK-0901"), headers: PAGE
    assert_select "dialog[data-gate=reason] [data-gate-preview]", text: /Quem é \["\]o empreiteiro\["\]\?” \(2 caracteres marcados/
    post question_drop_path("ASK-0901"), params: { reason: "já resolvido na reunião", gate: { ticket: ticket_in } }, headers: PAGE
    assert_equal [ "descartada", "já resolvido na reunião" ], Question.find_by!(code: "ASK-0901").then { [ it.status, it.drop_reason ] }

    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert Question.find_by!(code: "ASK-0901").pending?
  end

  # --- A duplicate pair (merge, keep) ---

  test "merges the pair in one click with the ticket Unir carries, and Desfazer brings the duplicate back" do
    keep = acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    sign_in_as_owner
    get reviews_path(item: "DUPE:#{keep.code}:TASK-0901")
    ticket = css_select("form[action='/tarefas/TASK-0901/unificacao'] input[name='gate[ticket]']").sole["value"]

    post task_merge_path("TASK-0901"), params: { into: keep.code, gate: { ticket: } }, headers: PAGE
    assert tasks(:forno).reload.merged?
    assert_equal "TASK-0901 entrou em #{keep.code}, que fica.", flash[:notice]
    assert flash[:undo].present?

    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert_equal "aberta", tasks(:forno).reload.status, flash[:alert]
  end

  test "lets an agent with no decider propose the merge to the owner, and refuses Auto-sync" do
    token_post task_merge_path("TASK-0904"), { into: "TASK-0902", prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ]
    assert_response :success
    proposal = Proposal.find_by!(code: response.parsed_body.dig("data", "proposal"))
    assert_equal [ "unificar-acao", "TASK-0904", "TASK-0902" ], [ proposal.kind, proposal.target.code, proposal.into.code ]
    assert tasks(:das).reload.open?

    token_post task_merge_path("TASK-0904"), { into: "TASK-0902" }, scopes: %w[ read write ], presence: "unattended"
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
  end

  test "keeps the two with the reason the dialog asks: the pair leaves the scan, and Desfazer puts it back" do
    keep = acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    sign_in_as_owner
    post task_not_duplicate_path("TASK-0901"), params: { other: keep.code }, headers: PAGE
    assert_select "dialog[data-gate=reason] [data-gate-preview]", text: /ficam as duas/

    post task_not_duplicate_path("TASK-0901"), params: { other: keep.code, reason: "uma é a limpeza, a outra a vistoria", gate: { ticket: ticket_in } }, headers: PAGE
    assert_match(/par julgado como tarefas diferentes/, flash[:notice])
    assert_empty DuplicatePair.unjudged.map { it.review_item.code }

    post event_undo_path(flash[:undo].last), params: { together: flash[:undo][0...-1] }
    assert_equal [ "DUPE:#{keep.code}:TASK-0901" ], DuplicatePair.unjudged.map { it.review_item.code }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    # Open proposals the batch may take: closing tasks of the bakery, each its own.
    def open_proposals(count)
      tasks = Task.where(code: %w[ TASK-0901 TASK-0904 TASK-0908 ]).order(:code).first(count)
      acting_as(:agent) do
        tasks.map { Proposal.propose(kind: "fechar-acao", target: it, summary: "#{it.title}: feito", **provenance_of(:agent)).code }
      end
    end

    # A proposal's task closed where the sweep did not see it (another session's write landing between the dialog and the
    # submit): accepting the proposal is then refused by the model, after its ticket was admitted.
    def close_behind_the_queue(code)
      Proposal.find_by!(code:).target.tap { it.update_column(:status, "fechada") }
    end

    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end

    def tickets_in
      response.body.scan(/name="gate\[tickets\]\[([^\]]+)\]" value="([^"]+)"/).to_h
    end

    def token_post(path, body, scopes:, presence: "agent", method: :post)
      Brain::BearerAuth.with_tokens("t" => { scopes:, presence: }) do
        process method, "#{path}.json", params: body.to_json, headers: JSON_HEADERS.merge("Authorization" => "Bearer t")
      end
    end
end
