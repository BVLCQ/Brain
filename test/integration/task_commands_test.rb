require "test_helper"

# Tarefas' writes through the command layer (P3-07; spec/03, spec/04 §4, G-09, G-10, L-21): every command × every presence
# on its real route, the owner's page answering each with a toast or with the model's reason, and the rules the board and
# the forms rest on. None has a gate: Descartar and Reabrir ask no
# reason (Q-38), and act at one press.
class TaskCommandsTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone

  setup :let_agents_bring_all

  # The owner's words, as a relaying agent quotes them: no gate asks for his literal yes here.
  QUOTE = "pode fazer isso"
  # What an agent alone or an unattended run says about where a fact came from (C-05).
  PROVENANCE = { prov: "observado", source: "SRC-0001" }.freeze

  # Who calls: the owner's session, or a token of this presence and these scopes, with the owner's words or not.
  CALLERS = {
    owner: nil,
    relay: { scopes: %w[ read write relay ], quote: QUOTE },
    agent: { scopes: %w[ read write ] },
    unattended: { scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  # A command's call, whether it happened, and per caller the voice its event speaks with, or the exact refusal.
  ROWS = {
    "actions.close" => { path: "/tarefas/TASK-0901/conclusao", body: { how: "conferido com o Heitor-demo", outcome: "forno pronto" },
      done: -> { Task.find_by_code!("TASK-0901").closed? },
      callers: { owner: "owner", relay: "agent", agent: "gate_required", unattended: "gate_required" } },
    "actions.reopen" => { path: "/tarefas/TASK-0906/reabertura", body: {}, done: -> { Task.find_by_code!("TASK-0906").open? },
      callers: { owner: "owner", relay: "agent", agent: "gate_required", unattended: "forbidden_presence" } },
    "actions.drop" => { path: "/tarefas/TASK-0901/descarte", body: {}, done: -> { Task.find_by_code!("TASK-0901").dropped? },
      callers: { owner: "owner", relay: "agent", agent: "gate_required", unattended: "forbidden_presence" } },
    "actions.park" => { path: "/tarefas/TASK-0901/depois", body: {}, done: -> { Task.find_by_code!("TASK-0901").parked? },
      callers: { owner: "owner", relay: "agent", agent: "validation", unattended: "forbidden_presence" } },
    "actions.unpark" => { verb: :delete, path: "/tarefas/TASK-0905/depois", body: {}, done: -> { !Task.find_by_code!("TASK-0905").parked? },
      callers: { owner: "owner", relay: "agent", agent: "validation", unattended: "forbidden_presence" } },
    "actions.confirm_due" => { path: "/tarefas/TASK-0903/prazo/confirmacao", body: { due: "2026-12-16" }, done: -> { !Task.find_by_code!("TASK-0903").due_suggested? },
      callers: { owner: "owner", relay: "agent", agent: "validation", unattended: "forbidden_presence" } },
    "actions.move" => { path: "/tarefas/TASK-0901/coluna", body: { column: "fazendo" }, done: -> { Task.find_by_code!("TASK-0901").status == "fazendo" },
      callers: { owner: "owner", relay: "agent", agent: "agent", unattended: "unattended" } },
    "actions.move to Depois" => { path: "/tarefas/TASK-0908/coluna", body: { column: "depois" }, done: -> { Task.find_by_code!("TASK-0908").parked? },
      callers: { owner: "owner", relay: "agent", agent: "validation", unattended: "forbidden_presence" } },
    "actions.update people and blockers" => { verb: :patch, path: "/tarefas/TASK-0901", body: { people: [ "heitor-demo" ], blocked: [ "TASK-0908" ] },
      done: -> { Task.find_by_code!("TASK-0901").then { it.people.map(&:slug) == [ "heitor-demo" ] && it.blocked_by.map(&:code) == [ "TASK-0908" ] } },
      callers: { owner: "owner", relay: "agent", agent: "agent", unattended: "unattended" } }
  }.freeze

  ROWS.each do |name, row|
    row[:callers].each do |who, expected|
      test "answers #{expected} to #{who} calling #{name}" do
        before, last_id = Event.count, Event.maximum(:id).to_i
        call row, who

        if expected.in?(%w[ owner agent unattended ])
          assert_response :success, response.body
          assert_equal true, response.parsed_body["ok"]
          assert row[:done].(), "#{name} happened"
          event = Event.where("id > ?", last_id).where.not(action: "approval_granted").order(:id).last
          assert_equal [ expected, (QUOTE if who == :relay) ], [ event.presence, event.quote ]
        else
          assert_response Brain::Error.for(expected).status
          assert_equal expected, response.parsed_body.dig("error", "code"), response.body
          assert_not row[:done].(), "#{name} did not happen"
          assert_equal before, Event.count, "nothing recorded"
        end
      end
    end
  end

  # #69: the date of nobody's word is a suggestion, and over the owner's it waits beside it, on every call.
  { agent: "gate_required", unattended: "forbidden_presence" }.each do |who, refusal|
    test "takes a date from #{who} as a suggestion with its reason, and never in the place of the owner's" do
      call({ path: "/tarefas", body: { title: "Assar a broa de milho", due: "20/12" } }, who)
      assert_equal [ "validation", "due_reason" ], response.parsed_body["error"].values_at("code", "field")

      call({ path: "/tarefas", body: { title: "Assar a broa de milho", due: "20/12", due_reason: "a festa é no dia 21" } }, who)
      assert_equal [ "2026-12-20", true, "a festa é no dia 21", [] ], response.parsed_body.dig("data", "task").values_at("due_on", "due_suggested", "due_reason", "due_proposals")

      call({ verb: :patch, path: "/tarefas/TASK-0903", body: { due: "2026-12-16" } }, who)
      assert_equal [ "2026-12-16", true ], response.parsed_body.dig("data", "task").values_at("due_on", "due_suggested"), "the suggested date, sent again"

      call({ verb: :patch, path: "/tarefas/TASK-0901", body: { due: "" } }, who)
      assert_equal refusal, response.parsed_body.dig("error", "code")

      call({ verb: :patch, path: "/tarefas/TASK-0901", body: { due: "21/12/2026", due_reason: "a lenha chega no dia 20" } }, who)
      assert_response :success
      proposal = Proposal.find_by!(kind: "mudar-prazo")
      assert_equal [ "2026-12-18", false, [ { "code" => proposal.code, "due_on" => "2026-12-21", "reason" => "a lenha chega no dia 20" } ] ],
        response.parsed_body.dig("data", "task").values_at("due_on", "due_suggested", "due_proposals")
      assert_equal [ "o prazo de TASK-0901 é do dono e ficou como está; a data 21/12/2026 espera por ele em #{proposal.code}, para aceitar ou rejeitar em Revisão" ],
        response.parsed_body["warnings"]
    end
  end

  test "sets a firm date in one step from the owner and from a relay of his words, over a suggestion or his own" do
    %w[ TASK-0903 TASK-0901 ].product(%i[ owner relay ]).each_with_index do |(code, who), index|
      call({ verb: :patch, path: "/tarefas/#{code}", body: { due: "2026-12-#{24 + index}" } }, who)

      assert_equal [ "2026-12-#{24 + index}", false ], response.parsed_body.dig("data", "task").values_at("due_on", "due_suggested"), "#{who} #{code}"
      assert_nil response.parsed_body["warnings"]
    end
  end

  test "shows the date an agent proposed beside the owner's, and the way to decide it" do
    acting_as(:agent) { tasks(:forno).suggest_due("2026-12-21", reason: "a lenha <b>chega</b>\u2028no dia 20", **PROVENANCE) }
    code = tasks(:forno).due_proposals.sole.code
    get "/dev/session"
    get "/tarefas/TASK-0901"

    assert_select "[data-fields] [data-due-proposal=#{code}]" do
      assert_select ".text-sug-date", text: "o agente sugere seg 21/12"
      assert_select "span", text: /a lenha <b>chega<\/b>/
      assert_select "a[aria-keyshortcuts=c][href=?]", "/revisao/#{code}", text: "Decidir em #{code}"
    end
    assert_select "[aria-keyshortcuts=c]", count: 1

    get "/revisao/#{code}"
    assert_select "dd", text: "mudar o prazo"
    assert_select "[data-review-actions]", text: /Aceitar/
    assert_no_broken_text
  end

  # -- The owner's page --------------------------------------------------------------------------------------------------

  test "moves a card from the board and comes back to it with a toast that offers Desfazer" do
    get "/dev/session"

    post "/tarefas/TASK-0901/coluna", params: { task: { column: "fazendo" } }, headers: { "Referer" => "http://127.0.0.1/tarefas?filtro=abertas,feitas" }

    assert_redirected_to "http://127.0.0.1/tarefas?filtro=abertas,feitas"
    follow_redirect!
    assert_select "#toasts", text: /Tarefa TASK-0901 em Fazendo/
    assert_select "#toasts form[action^='/eventos/'] button", text: "Desfazer"
    assert_select "[data-column=fazendo] [data-card=TASK-0901]"
  end

  test "answers a refused move with the model's reason in a toast, in the owner's words, and leaves the card where it was" do
    get "/dev/session"

    assert_no_difference -> { Event.count } do
      post "/tarefas/TASK-0902/coluna", params: { task: { column: "fazendo" } }, headers: { "Referer" => "http://127.0.0.1/tarefas" }
    end

    assert_redirected_to "http://127.0.0.1/tarefas"
    follow_redirect!
    assert_select "#toasts .alert-error > span", text: "TASK-0902 segue bloqueada por TASK-0903 — resolva o bloqueio para movê-la"
    assert_no_match %r{task_updated}, response.body
    assert_select "[data-column=aguardando] [data-card=TASK-0902]"
    assert_no_broken_text
  end

  test "parks and unparks from the task's page, and keeps the doing task's status out of Depois as Brain 2 does" do
    get "/dev/session"

    post "/tarefas/TASK-0908/coluna", params: { task: { column: "depois" } }
    task = Task.find_by_code!("TASK-0908")
    assert task.parked?
    assert_equal "aberta", task.status, "what was being done goes back to A fazer (--park --status aberta)"
    assert_equal %w[ task_parked task_updated ], task.events.order(:id).pluck(:action)

    delete "/tarefas/TASK-0908/depois"
    assert_not task.reload.parked?
    follow_redirect!
    assert_select "#toasts", text: /saiu de Depois/
  end

  # Q-38: no dialog and no reason. What the drop settled comes back with it.
  test "drops and reopens a task at one press, with Desfazer, and says nothing of a reason nobody gave" do
    proposal = acting_as(:agent) { Proposal.propose(kind: "fechar-acao", summary: "Fechar", target: tasks(:forno), **PROVENANCE) }
    get "/dev/session"
    get "/tarefas/TASK-0901"
    assert_select "form[action='/tarefas/TASK-0901/descarte'] button[aria-keyshortcuts=x]", text: "Descartar"

    post "/tarefas/TASK-0901/descarte", headers: { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/tarefas/TASK-0901" }
    assert_redirected_to "http://127.0.0.1/tarefas/TASK-0901"
    follow_redirect!
    assert_select "#toasts .alert > span", text: "Tarefa TASK-0901 descartada."
    assert_equal "Descartada.", css_select("[data-dropped]").sole.text.squish
    assert_select "[data-history-entry=task_dropped]", text: /motivo|·/i, count: 0
    assert_not_predicate proposal.reload, :pending?

    post css_select("#toasts form[action^='/eventos/']").sole["action"], params: { together: css_select("#toasts input[name='together[]']").map { it["value"] } }
    assert_equal [ true, true ], [ tasks(:forno).reload.open?, proposal.reload.pending? ], flash[:alert]

    post "/tarefas/TASK-0906/reabertura", headers: { "Referer" => "http://127.0.0.1/tarefas" }
    assert_redirected_to "http://127.0.0.1/tarefas"
    follow_redirect!
    assert_select "#toasts .alert > span", text: "Tarefa TASK-0906 reaberta."
    post css_select("#toasts form[action^='/eventos/']").sole["action"]
    assert_predicate tasks(:farinha).reload, :closed?
    assert_equal 0, Approval.count, "no gate, so no approval of one"
  end

  test "keeps and shows the reason an agent brings with the owner's words" do
    call({ path: "/tarefas/TASK-0901/descarte", body: { reason: "a reforma já resolve", duplicate_of: "TASK-0902" } }, :relay)
    assert_response :success
    get "/dev/session"
    get "/tarefas/TASK-0901"
    assert_match(/\ADescartada\. Motivo: a reforma já resolve\. Duplicada de TASK-0902/, css_select("[data-dropped]").sole.text.squish)
    assert_select "[data-history-entry=task_dropped]", text: /a reforma já resolve/

    call({ path: "/tarefas/TASK-0901/reabertura", body: { reason: "a reforma atrasou" } }, :relay)
    get "/dev/session"
    get "/tarefas/TASK-0901"
    assert_select "[data-dropped]", count: 0
    assert_select "[data-history-entry=task_reopened]", text: /a reforma atrasou/
  end

  test "closes with how and outcome from Concluir's dialog, says «concluída» when how is left blank, and notes what it unblocks" do
    get "/dev/session"

    get "/tarefas/TASK-0903/conclusao/nova"
    assert_select "dialog#form-dialog[data-form-dialog='actions.close']" do
      assert_select "h2", text: "Concluir TASK-0903"
      assert_select "input[name='task[how]'][placeholder=concluída][maxlength=500]"
      assert_select "textarea[name='task[outcome]'][maxlength='2000']"
      assert_select "a[aria-keyshortcuts=Escape][href=?]", "/tarefas/TASK-0903", text: /Cancelar/
    end
    assert_no_broken_text

    post "/tarefas/TASK-0903/conclusao", params: { task: { how: "   \u0085", outcome: "" } }

    assert_redirected_to "/tarefas/TASK-0903"
    closure = Task.find_by_code!("TASK-0903").closure
    assert_equal [ "concluída", nil ], [ closure.how, closure.outcome ]
    assert_equal [ "desbloqueada (TASK-0903 fechada)" ], Task.find_by_code!("TASK-0902").notes.pluck(:body)
  end

  test "puts Concluir's dialog back with the model's refusal when the task is no longer open" do
    get "/dev/session"

    post "/tarefas/TASK-0906/conclusao", params: { task: { how: "de novo" } }

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog [data-form-error]", text: "TASK-0906 não está aberta (fechada)"
    assert_select "input[name='task[how]'][value='de novo']"
  end

  test "refuses a how or an outcome over its length, as the JSON face does" do
    get "/dev/session"

    post "/tarefas/TASK-0901/conclusao.json", params: { how: "x" * 501 }.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :bad_request
    assert_equal [ "usage", "how" ], response.parsed_body["error"].values_at("code", "field")
    assert Task.find_by_code!("TASK-0901").open?
  end

  test "brings a task someone owes him to his own list with Para mim, owner and list together" do
    get "/dev/session"

    patch "/tarefas/TASK-0904", params: { task: { list: "mine" } }

    task = Task.find_by_code!("TASK-0904")
    assert_equal [ "mine", "voce" ], [ task.list, task.owner.slug ]
  end

  test "confirms a suggested due date with a toast that says the day, in the machine's zone" do
    get "/dev/session"

    get "/tarefas/TASK-0903"
    assert_select "form[action=?] input[name=?][value=?]", "/tarefas/TASK-0903/prazo/confirmacao", "task[due]", "2026-12-16"
    post "/tarefas/TASK-0903/prazo/confirmacao", params: { task: { due: "2026-12-16" } }
    follow_redirect!

    assert_select "#toasts .alert > span", text: "Prazo de TASK-0903 confirmado: qua 16/12."
    task = Task.find_by_code!("TASK-0903")
    assert_not task.due_suggested?
    assert_equal "Caio-demo prometeu o orçamento na reunião de 10/12", task.due_reason, "the reason it was suggested for stays"
  end

  test "confirms no date he did not see: one the agent changed since is said, and asked again" do
    get "/dev/session"
    acting_as(:unattended) { tasks(:orcamento_forno).suggest_due("2027-03-30", reason: "o Caio-demo adiou", **PROVENANCE) }

    post "/tarefas/TASK-0903/prazo/confirmacao", params: { task: { due: "2026-12-16" } }
    follow_redirect!
    assert_select "#toasts .alert > span", text: "o prazo sugerido agora é 30/03/2027, outro que não o confirmado — confira e confirme de novo"
    assert_select "input[name=?][value=?]", "task[due]", "2027-03-30"

    [ {}, { task: { prov: "x" } } ].each do |params|
      post "/tarefas/TASK-0903/prazo/confirmacao", params: params
      follow_redirect!
      assert_select "#toasts .alert > span", text: "Esta página estava desatualizada e nada foi confirmado: confira a data sugerida e confirme de novo."
    end

    [ {}, { due: "" }, { due: "16/12" } ].each do |body|
      call({ path: "/tarefas/TASK-0903/prazo/confirmacao", body: }, :relay)
      assert_equal "due", response.parsed_body.dig("error", "field"), body.inspect
    end
    assert_predicate tasks(:orcamento_forno).reload, :due_suggested?
  end

  # -- People and blockers (G-10, U11) ---------------------------------------------------------------------------------

  test "adds and takes off people and blockers from Editar, one event each, and an emptied list takes them all off" do
    get "/dev/session"

    patch "/tarefas/TASK-0901", params: { task: { people: [ "heitor-demo", "Marina-demo" ], blocked: [ "TASK-0908" ] } }
    task = Task.find_by_code!("TASK-0901")
    assert_equal %w[ heitor-demo marina-demo ], task.people.map(&:slug).sort
    assert_equal %w[ TASK-0908 ], task.blocked_by.map(&:code)
    assert_equal %w[ task_blocked task_involved task_involved ], task.events.pluck(:action).sort

    patch "/tarefas/TASK-0901", params: { "task[people][]" => "", "task[blocked][]" => "" }
    assert_empty task.reload.people
    assert_empty task.blocked_by
    assert_equal %w[ task_unblocked task_uninvolved task_uninvolved ], task.events.where("id > ?", task.events.minimum(:id) + 2).pluck(:action).sort
  end

  test "records nothing for a list of people or blockers already as given, and says nothing changed" do
    get "/dev/session"

    assert_no_difference -> { Event.count } do
      patch "/tarefas/TASK-0902", params: { task: { blocked: [ "TASK-0903" ], people: [ "" ] } }
    end
    follow_redirect!
    assert_select "#toasts .alert > span", text: "Nada mudou em TASK-0902."
  end

  test "puts Editar back with the model's refusal when a task would block itself" do
    get "/dev/session"

    patch "/tarefas/TASK-0901", params: { task: { blocked: [ "TASK-0901" ] } }

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog", text: /TASK-0901 não pode bloquear a si mesma/
    assert_empty Task.find_by_code!("TASK-0901").blocked_by
  end

  test "caps the blockers a task lists, as the JSON face does" do
    get "/dev/session"

    patch "/tarefas/TASK-0901.json", params: { blocked: [ "TASK-0908" ] * 51 }.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :bad_request
    assert_equal [ "usage", "blocked" ], response.parsed_body["error"].values_at("code", "field")
  end

  test "offers the open tasks as blockers in the combobox, by code or title, folded" do
    get "/dev/session"

    get "/formularios/opcoes/tasks", params: { q: "forno" }

    assert_select "li[data-value]", minimum: 2
    assert_select "li[data-value=TASK-0901]", text: /Conferir o forno a lenha/
    assert_select "li[data-value=TASK-0906]", count: 0
  end

  # -- Lists (G-10, L-21) -------------------------------------------------------------------------------------------------

  test "refuses a mine task owned by someone else, beside the list field, and keeps what the owner typed" do
    get "/dev/session"

    assert_no_difference -> { Task.count } do
      post "/tarefas", params: { task: { title: "Trazer a lenha de eucalipto", list: "mine", owner: "caio-demo" } }
    end

    assert_response :unprocessable_content
    assert_select "fieldset[data-field=list]", text: /lista mine é sua \(voce\), mas o dono é caio-demo/
    assert_select "input[name='task[title]'][value=?]", "Trazer a lenha de eucalipto"
  end

  test "refuses to hand a mine task to someone else without moving it to another list" do
    get "/dev/session"

    patch "/tarefas/TASK-0901", params: { task: { owner: "caio-demo" } }

    assert_response :unprocessable_content
    assert_select "fieldset[data-field=list]", text: /para dar a caio-demo mude a lista junto/
    assert_equal "voce", Task.find_by_code!("TASK-0901").owner.slug
  end

  test "accepts the owner's own task on Aguardando with the L-21 warning, in the toast and on its page while it holds" do
    get "/dev/session"

    post "/tarefas", params: { task: { title: "Esperar a entrega do fermento", list: "waiting" } }
    follow_redirect!

    warning = "Atenção: ela está em Aguardando de outros com você como dono — confira se não é sua, da lista Minhas."
    assert_select "#toasts", text: /#{Regexp.escape(warning)}/
    assert_select "[data-list-warning]", text: warning
    assert_no_match %r{lista mine|waiting com}, response.body, "the page names the lists as it shows them"

    post "/tarefas.json", params: { title: "Esperar o fermento seco", list: "watching" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_equal [ "watching com você como dono — confira se não é da lista mine" ], response.parsed_body["warnings"]
  end

  # -- Dates in the machine's zone (B-14) --------------------------------------------------------------------------------

  # 23:30 UTC on Monday the 14th is Tuesday 13:30 at UTC+14 and Monday 20:30 at UTC-3: the day a close is recorded on,
  # and the day "amanhã" names for Prazo, are the machine's, never UTC's.
  { "UTC" => [ Date.new(2026, 12, 14), Date.new(2026, 12, 15) ], "America/Sao_Paulo" => [ Date.new(2026, 12, 14), Date.new(2026, 12, 15) ],
    "Pacific/Kiritimati" => [ Date.new(2026, 12, 15), Date.new(2026, 12, 16) ] }.each do |zone, (today, tomorrow)|
    test "closes on the machine's day and reads Prazo's amanhã in its zone at a day's edge, in #{zone}" do
      ENV["TZ"] = zone
      travel_to Time.utc(2026, 12, 14, 23, 30) do
        get "/dev/session"

        post "/tarefas/TASK-0901/conclusao", params: { task: { how: "feito" } }
        assert_equal today, Task.find_by_code!("TASK-0901").closure.closed_on
        assert_equal today, Task.find_by_code!("TASK-0901").events.sole.occurred_on

        patch "/tarefas/TASK-0908/prazo", params: { task: { due: "amanhã" } }
        assert_equal tomorrow, Task.find_by_code!("TASK-0908").due_on
      end
    end
  end

  private
    def call(row, who)
      verb = row.fetch(:verb, :post)
      caller = CALLERS.fetch(who)

      if caller.nil?
        get "/dev/session"
        process verb, "#{row[:path]}.json", params: row[:body].to_json, headers: { "Content-Type" => "application/json" }
      else
        body = row[:body].merge(who.in?(%i[ agent unattended ]) ? PROVENANCE : {}).merge(caller[:quote] ? { quote: caller[:quote] } : {})
        Brain::BearerAuth.with_tokens("t" => { scopes: caller[:scopes], presence: caller.fetch(:presence, "agent") }) do
          process verb, "#{row[:path]}.json", params: body.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
        end
      end
    end
end
