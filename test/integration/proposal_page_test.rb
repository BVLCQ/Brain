require "test_helper"

# A proposal's page in Revisão (spec/04 §4–5): the queue's anatomy with its gate shown read-only, how it was settled,
# every field and its history from the events, at its code in any accepted form, read-only on the bakery.
class ProposalPageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing a proposal" do
    get proposal_path("PROP-0901")

    assert_response :unauthorized
  end

  test "shows an open proposal with the queue's anatomy, its decision and every field" do
    sign_in_as_owner
    get proposal_path("PROP-0901")

    assert_response :success
    assert_select "h1", count: 1, text: "Proposta PROP-0901"
    assert_select "header p", text: "Proposta do agente · espera você"
    assert_select "header a[href=?]", "/revisao", text: "Revisão"
    assert_select "[data-settled]", count: 0
    assert_select "article[data-review-item=PROP-0901][data-gate=confirm]" do
      assert_select "h2", text: "“Encomendar o forno novo leva 2h com a visita do fornecedor”"
      assert_select "[data-gate-rule]", text: "Aceitar aplica o efeito; rejeitar pede um motivo."
    end
    assert_select "dl" do
      assert_select "dd", text: "reestimar o esforço"
      assert_select "dd a.b-code[href=?]", "/tarefas/TASK-0902", text: "TASK-0902"
      assert_select "dd", text: /Encomendar o forno novo/
      assert_select "dd", text: "“Na reunião da obra de 10/12, o fornecedor pediu uma visita antes do pedido”"
      assert_select "dd", text: /SRC-0001\s+\[observado\]/
      assert_select "dd", text: "sex 11/12 · há 3 dias"
    end
    assert_select "[data-history] [data-empty]", text: /\ANenhum evento registrado\. Cada mudança desta proposta/
    assert_select "article[data-review-item=PROP-0901] form[action=?] input[name=effort]", "/revisao/PROP-0901/aceite"
    assert_select "article[data-review-item=PROP-0901] form[action=?] button[aria-keyshortcuts=x]", "/revisao/PROP-0901/rejeicao"
    assert_no_broken_text
  end

  test "shows a door's exact payload and the pair a duplicate proposal names" do
    sign_in_as_owner

    get proposal_path("PROP-0904")
    assert_select "article[data-gate=exact_payload] [data-payload]", text: /Atalho para duplicar uma tarefa\s+Seria útil duplicar/

    proposal = acting_as(:agent) { Proposal.propose(kind: "unificar-acao", target: "TASK-0901", into: "TASK-0902", summary: "São o mesmo forno", **provenance_of(:agent)) }
    get proposal_path(proposal.code)
    assert_select "dd a.b-code[href=?]", "/tarefas/TASK-0901"
    assert_select "dd a.b-code[href=?]", "/tarefas/TASK-0902"
  end

  test "says of an accepted date what it did, and of a refused one nothing of the date the task has now" do
    suggest = ->(on) { acting_as(:agent) { tasks(:forno).reload.suggest_due(on, reason: "a lenha chega", **provenance_of(:agent)) } && tasks(:forno).due_proposals.sole }
    accepted = suggest.("2026-12-21")
    acting_as(:owner) { accepted.accept }
    refused = suggest.("2026-12-22")
    acting_as(:owner) { tasks(:forno).reload.set_due("2026-12-23") }
    sign_in_as_owner

    { accepted => "“Mudar o prazo de TASK-0901 para 21/12/2026, no lugar de 18/12/2026 · TASK-0901 (Conferir o forno a lenha)”",
      refused => "Mudar o prazo de TASK-0901 para 22/12/2026 · TASK-0901 (“Conferir o forno a lenha”)" }.each do |proposal, effect|
      get proposal_path(proposal.code)
      assert_select "article[data-review-item=#{proposal.code}] p", text: "Se aceitar: #{effect}"
    end
  end

  test "says how a settled proposal ended, with its history from the events" do
    proposal = proposals(:vitrine_no_plano)
    acting_as(:owner) { proposal.reject(reason: "a vitrine fica para o ano que vem") }
    sign_in_as_owner
    get proposal_path(proposal.code)

    assert_select "header p", text: "Proposta do agente · rejeitada"
    assert_select "[data-settled]", text: "Rejeitada em seg 14/12. Motivo: a vitrine fica para o ano que vem"
    assert_select "[data-history] li", text: /rejeitou PROP-0902/i
    assert_select "main form", count: 0
  end

  test "drops the open item's gate rule and age from a settled proposal" do
    proposal = proposals(:vitrine_no_plano)
    sign_in_as_owner

    get proposal_path(proposal.code)
    assert_select "article[data-review-item=PROP-0902] [data-gate-rule]", 1
    assert_select "article[data-review-item=PROP-0902] [data-age]", 1

    acting_as(:owner) { proposal.reject(reason: "a vitrine fica para o ano que vem") }
    get proposal_path(proposal.code)
    assert_select "[data-settled]", 1
    assert_select "article[data-review-item=PROP-0902]" do
      assert_select "[data-gate-rule], [data-age]", 0
    end
  end

  test "takes a proposal's legacy code, links a held source, and answers 404 for none" do
    proposals(:reestimar_forno_novo).update_column(:source, "SRC-0901")
    sign_in_as_owner

    get "/revisao/R-901"
    assert_select "h1", text: "Proposta PROP-0901"
    assert_select "dd a.b-code[href=?]", "/documentos/SRC-0901", text: "SRC-0901"

    get "/revisao/PROP-9999"
    assert_response :not_found
  end

  test "escapes what the agent wrote" do
    proposal = acting_as(:agent) do
      Proposal.propose(kind: "outro", summary: "<script>alert(\"prop\")</script>", evidence: "<img src=x onerror=alert(1)>", **provenance_of(:agent))
    end
    sign_in_as_owner
    get proposal_path(proposal.code)

    assert_select "main script, main img", count: 0
    assert_includes response.body, "&lt;script&gt;alert(&quot;prop&quot;)&lt;/script&gt;"
    assert_includes response.body, "&lt;img src=x onerror=alert(1)&gt;"
  end

  test "renders a proposal in the same number of queries however long its history" do
    proposal = proposals(:vitrine_no_plano)
    sign_in_as_owner
    acting_as(:owner) { proposal.reject(reason: "fica para depois") }
    before = queries_in { get proposal_path(proposal.code) }
    acting_as(:owner) do
      proposal.reopen(reason: "voltou a fazer sentido")
      proposal.reject(reason: "de novo não")
    end

    assert_equal before, queries_in { get proposal_path(proposal.code) }
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
