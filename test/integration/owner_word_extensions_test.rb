require "test_helper"

# What the owner decided on a task, a proposal, an opportunity and a process, and the commands that would take it back
# (OwnerWordMatrix). A task's every field is Task::OwnerMatrix's; here its commands answer for themselves.
class OwnerWordExtensionsTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix, TaskTestHelper

  setup do
    acting_as(:owner) { %w[ processes opportunities ].each { Extension.turn_on(it) } }
  end

  holds_his_word({
    "actions.close" => { "a close he took back" => [
      -> { undone(tasks(:forno)) { it.close(evidence: evidences(:forno_conferido), **provenance_of(:agent)) } },
      { task_id: "TASK-0901", signal: "tracker_done", signal_original: "SRC-0904", signal_card: "OBRA-12" } ] },
    "actions.merge" => { "two tasks he judged different" => [
      -> { tasks(:cardapio).not_duplicate(tasks(:forno_novo), reason: "são duas") }, { task_id: "TASK-0908", into: "TASK-0902" } ] },
    "actions.move" => { "the column he took it from" => [ -> { tasks(:cardapio).edit(status: "aberta") }, { task_id: "TASK-0908", column: "fazendo" } ] },
    "actions.not_dup" => { "a judgement he took back" => [
      -> { tasks(:cardapio).then { it.not_duplicate(tasks(:forno_novo), reason: "são duas") && it.retract_not_duplicate(tasks(:forno_novo)) } },
      { task_id: "TASK-0908", other: "TASK-0902", reason: "são duas" } ] },
    "actions.open" => { "a task he dropped, whatever source it comes from" => [
        -> { by_agent { Task.open(title: "Comprar carvão", prov: "doc", source: "SRC-0904") }.drop(reason: "já temos") }, { title: "comprar CARVÃO.", source: "SRC-0901" }, :proposed ],
      "a task he closed, from the same source read again" => [
        -> { by_agent { Task.open(title: "Comprar lenha", prov: "doc", source: "SRC-0904") }.close; pulled_again },
        -> { { title: "Comprar lenha", source: pulled_again.code } } ] },
    "actions.update" => { "a title he changed" => [ -> { tasks(:forno).edit(title: "Conferir a chaminé") }, { id: "TASK-0901", title: "Conferir o forno a lenha" } ] },
    "opportunities.add" => { "an opportunity he discarded" => [
      -> { by_agent { Opportunities::Opportunity.add(title: "Vender pão congelado", area: "producao", **PROVENANCE.symbolize_keys) }.change_status("descartada", reason: "não") },
      { title: "Vender pão congelado", area: "producao" } ] },
    "events.undo" => { "a proposal he put back in the queue" => [ -> { proposals(:fechar_forno_rejeitada).reopen(reason: "vale ver") }, -> { { event_id: Event.maximum(:id) } } ],
      "a proposal he opened" => [ -> { Proposal.propose(kind: "outro", summary: "Trocar o toldo") }, -> { { event_id: Event.maximum(:id) } } ] },
    "opportunities.rename" => { "a title he changed" => [
      -> { opportunities_opportunities(:encomendas).then { @title = it.title; it.rename("Encomendas") } }, -> { { code: "OPP-0091", title: @title } } ] },
    "opportunities.score" => { "the scores he confirmed" => [
      -> { opportunities_opportunities(:encomendas).rate(impact: 2, confidence: 3, ease: 3) }, { code: "OPP-0091", impact: 5, confidence: 5, ease: 5 } ] },
    "opportunities.status" => { "one he discarded" => [
      -> { opportunities_opportunities(:encomendas).change_status("descartada", reason: "não") }, { code: "OPP-0091", status: "ideia" } ],
      "one he added" => [ -> { @added = Opportunities::Opportunity.add(title: "Vender café", area: "producao") }, -> { { code: @added.code, status: "descartada", reason: "não" } } ] },
    "opportunities.update" => { "a problem he wrote" => [
      -> { opportunities_opportunities(:encomendas).revise(problem: "telefone ocupado") }, { code: "OPP-0091", problem: "" } ],
      "the goal his promotion gave" => [ -> { opportunities_opportunities(:encomendas).promote(level: "project", goal: "GOAL-91") }, { code: "OPP-0091", goal: "" } ],
      "a person he took off" => [
        -> { opportunities_opportunities(:encomendas).then { it.revise(people: %w[ caio-demo sonia-demo ]) && it.revise(people: %w[ sonia-demo ]) } },
        { code: "OPP-0091", people: %w[ sonia-demo marina-demo caio-demo ] } ] },
    "processes.add" => { "a process he retired" => [
      -> { by_agent { Processes::Process.add(title: "Contar o caixa", area: "producao", **PROVENANCE.symbolize_keys) }.retire(reason: "virou máquina") },
      { title: "Contar o caixa", area: "producao" } ] },
    "processes.retire" => { "a process he added" => [
        -> { @process = Processes::Process.add(title: "Contar o caixa", area: "producao") }, -> { { code: @process.code, reason: "virou máquina" } } ],
      "a process he brought back" => [ -> { processes_processes(:levain).then { it.retire(reason: "parou") && it.reinstate } }, { code: "PROC-0091", reason: "parou" } ] },
    "processes.update" => { "a title he changed" => [
      -> { processes_processes(:levain).then { @title = it.title; it.revise(title: "Levain") } }, -> { { code: processes_processes(:levain).code, title: @title } } ] },
    "proposals.propose" => { "a proposal he rejected" => [
        -> { by_agent { Proposal.propose(kind: "outro", summary: "Trocar o forno", evidence: "rachou", **PROVENANCE.symbolize_keys) }.reject(reason: "não") },
        { kind: "outro", summary: "trocar o FORNO", evidence: "rachou." }, "validation" ],
      "a proposal he took out of the queue" => [
      -> { undone(by_agent { Proposal.propose(kind: "outro", summary: "Trocar a lenha", evidence: "acabou", **PROVENANCE.symbolize_keys) }) },
      { kind: "outro", summary: "Trocar a lenha", evidence: "acabou" }, "validation" ] }
  }, acts: %w[ Proposal Opportunities::Opportunity Processes::Process ], no_word: {
    "proposal_accepted" => "what it did is the task's own word", "proposal_evidenced" => "a reason beside the others, which decides nothing",
    "proposal_superseded" => "the sweep's, which speaks for the system", "opportunity_evidenced" => "a source seen, which moves no stage"
  })

  private
    def pulled_again
      by_agent { Original.snapshot(key: originals(:slack_forno).key, content: "OBRA-12 Done, às 18h", source: "slack") }
    end
end
