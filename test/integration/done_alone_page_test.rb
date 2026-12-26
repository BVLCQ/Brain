require "test_helper"

# "O que o agente fez sozinho" (D-03, P3-15): today's autonomous changes, an agent's or an Auto-sync run's alone on a hard
# signal, in the machine's day, each with its evidence, provenance and Desfazer, which answers as the drawer's does.
class DoneAlonePageTest < ActionDispatch::IntegrationTest
  # The clock is pinned (TaskTestHelper): the page lists the machine's day, so a test that moves the clock from the
  # real one crosses that day's midnight whenever the suite runs from 23:57 in its zone, and what it closed is no
  # longer today's (#195).
  include MachineZone, TaskTestHelper, QueryCounting

  # The zones testing.md names for a day's edge: CI's, the fixtures', and the first to reach a new day.
  ZONES = %w[ UTC America/Sao_Paulo Pacific/Kiritimati ].freeze

  setup { get dev_session_path }

  test "lists what an agent and an Auto-sync run did alone today, with the evidence, the provenance and Desfazer" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido), prov: "doc", source: "SRC-0904")
    close_alone(:unattended, tasks(:centeio), evidences(:reuniao_obra), prov: "observado", source: "SRC-0901")
    acting_as(:owner) { tasks(:das).close }
    acting_as(:relay) { tasks(:forno_novo).close(evidence: evidences(:dono_disse), prov: "declarado", source: "chat") }
    acting_as(:agent) { tasks(:cardapio).add_note("Conferir a farinha", prov: "observado", source: "SRC-0904") }

    get activity_done_alone_path

    assert_response :success
    assert_no_broken_text
    assert_select "h1", "O que o agente fez sozinho"
    assert_select "header p", "Hoje · 2 ações · 2 em vigor"
    assert_select "tbody tr", 2
    assert_select "tr##{row(forno)}[aria-current=true]" do
      assert_select "[data-activity-line]", text: "Agente claude-code fechou TASK-0901"
      assert_select "[data-evidence]", "card movido para Concluído"
      assert_select ".badge", "[doc]"
      assert_select "a.b-code", "SRC-0904"
      assert_select "form[action=?] button[data-command=undo-entry]", event_undo_path(forno), text: "Desfazer"
    end
    assert_select "tbody tr:nth-child(2) [data-activity-line]", "Auto-sync fechou TASK-0905"
    assert_select "tbody tr:nth-child(2) [data-evidence]", "reunião que aconteceu"
    assert_select "[data-closure] h2", "Fechamento · TASK-0901"
    assert_select "[data-closure] dd", text: "concluída"
  end

  test "picks the row whose closure shows below the table" do
    close_alone(:agent, tasks(:forno), evidences(:forno_conferido))
    centeio = close_alone(:agent, tasks(:centeio), evidences(:reuniao_obra), outcome: "Fornada de teste aprovada")

    get activity_done_alone_path(evento: centeio.id)

    assert_select "tr[aria-current=true]", 1
    assert_select "tr##{row(centeio)}[aria-current=true]"
    assert_select "[data-closure] h2", "Fechamento · TASK-0905"
    assert_select "[data-closure] dd", text: "Fornada de teste aprovada"
  end

  test "shows the win the closure came to, never one from an earlier close or after the task changed again" do
    earlier = travel_to(1.hour.ago) { acting_as(:owner) { Win.record(title: "Forno conferido na semana passada", ref: tasks(:forno).code) } }
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido))

    get activity_done_alone_path
    assert_select "[data-closure] h2", "Fechamento · TASK-0901"
    assert_select "[data-closure] dt", { text: "Conquista", count: 0 }, "#{earlier.code} came before this close"

    travel 1.minute
    win = acting_as(:owner) { Win.record(title: "Forno a lenha conferido", ref: tasks(:forno).code) }
    get activity_done_alone_path(evento: forno.id)
    assert_select "[data-closure] dd", text: /#{win.code}.*Forno a lenha conferido/m

    travel 1.minute
    acting_as(:owner) { tasks(:forno).reopen(reason: "Faltou conferir a porta") }
    travel 1.minute
    acting_as(:owner) { Win.record(title: "Porta do forno conferida", ref: tasks(:forno).code) }
    get activity_done_alone_path(evento: forno.id)
    assert_select "[data-closure] dd", text: /#{win.code}/
    assert_select "[data-closure] dd", text: /Porta do forno conferida/, count: 0
  end

  # P4-09: the rich close records its win with the close, and names it.
  test "shows the win a rich close recorded, and none once the close is undone" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido), win: "Forno a lenha conferido", impact: "Fornadas de Natal garantidas")
    win = tasks(:forno).wins.sole

    get activity_done_alone_path
    assert_select "[data-closure] dd", text: /#{win.code}.*Forno a lenha conferido/m

    post event_undo_path(forno), headers: { "Referer" => activity_done_alone_url }
    get activity_done_alone_path
    assert_select "tr##{row(forno)} [data-undone]", "desfeito"
    assert_select "[data-closure] dt", { text: "Conquista", count: 0 }
    assert_not Win.exists?(code: win.code)
  end

  test "marks an undone change, counts what still holds, and says so as Início does, a redo included" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido))
    close_alone(:agent, tasks(:centeio), evidences(:reuniao_obra))

    reopening = acting_as(:owner) { forno.undo }.sole
    get activity_done_alone_path
    assert_select "header p", "Hoje · 2 ações · 1 em vigor"
    assert_select "tr##{row(forno)}" do
      assert_select "[data-undone]", "desfeito"
      assert_select "a.line-through[data-activity-line]"
      assert_select "form", 0
    end
    assert_equal 1, done_alone_on_home

    acting_as(:owner) { reopening.undo }
    get activity_done_alone_path
    assert_select "header p", "Hoje · 2 ações · 2 em vigor"
    assert_select "tr##{row(forno)} [data-undone]", 0
    assert_equal 2, done_alone_on_home
  end

  test "says when everything was undone" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido))
    acting_as(:owner) { forno.undo }

    get activity_done_alone_path

    assert_select "header p", "Hoje · 1 ação · 0 em vigor"
    assert_select "[data-all-undone]", text: /Você desfez tudo/
  end

  test "undoes from the row and comes back to the page with the toast" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido))

    post event_undo_path(forno), headers: { "Referer" => activity_done_alone_url }
    assert_redirected_to activity_done_alone_url
    follow_redirect!

    assert_select "#toasts .alert", text: /Desfeito: fechou TASK-0901/
    assert_select "tr##{row(forno)} [data-undone]", "desfeito"
    assert tasks(:forno).reload.open?
  end

  test "offers no Desfazer once the record changed after the change" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido))
    acting_as(:owner) { tasks(:forno).add_note("O forno ficou ótimo") }

    get activity_done_alone_path

    assert_select "tr##{row(forno)}" do
      assert_select "form", 0
      assert_select "[data-undone]", 0
    end
  end

  test "escapes the agent's words: the signal's quote and how the task was closed" do
    evidence = acting_as(:relay) { Evidence.record(kind: "owner_said", quote: "<img src=x onerror=alert(1)> pode fechar#{"!" * 200}") }
    close_alone(:agent, tasks(:forno), evidence, how: "<b>feito</b> no forno")

    get activity_done_alone_path

    assert_select "tbody img", 0
    assert_select "[data-closure] b", 0
    assert_select "tbody td", text: /“<img src=x onerror=alert\(1\)> pode fechar!+…”/
    assert_select "[data-closure] dd", text: /<b>feito<\/b>/
    assert_select "[data-evidence]", "você disse"
  end

  test "keeps to the machine's day at its edges, wherever the machine is" do
    # A watched task never closes alone (G-10), so the third is one of the owner's own.
    ZONES.zip([ tasks(:forno), tasks(:centeio), tasks(:cardapio) ]).each do |zone, task|
      ENV["TZ"] = zone
      Current.reset
      late = ActiveSupport::TimeZone[zone].local(2026, 12, 14, 23, 30)

      event = travel_to(late) { close_alone(:agent, task, evidences(:forno_conferido)) }

      travel_to(late + 29.minutes) do
        assert_includes rows_on_page, event.id, "#{zone}: the change belongs to its own day until midnight"
        assert_equal rows_on_page.size, Cockpit.new.done_alone
      end
      travel_to(late + 31.minutes) do
        assert_not_includes rows_on_page, event.id, "#{zone}: a new day starts without yesterday's changes"
        assert_equal rows_on_page.size, Cockpit.new.done_alone
      end
    end
  end

  test "says what to expect when the agent did nothing alone today" do
    get activity_done_alone_path

    assert_select "[data-done-alone-empty] h2", "O agente ainda não agiu sozinho hoje"
    assert_select "[data-done-alone-empty] [data-next-step]"
    assert_select "[data-done-alone-empty] a[href=?]", reviews_path
    assert_select "table", 0
    assert_select "[data-signals-stopped]", 0
    assert_no_broken_text
  end

  test "says which signals his stopped sources do not bring, and nothing of a kind he never listed or that another source brings" do
    close_alone(:agent, tasks(:forno), evidences(:forno_conferido))
    notice = -> { get activity_done_alone_path; css_select("[data-signals-stopped]").map { it.text.squish } }
    assert_empty notice.call, "every extension is off, and he listed no source"

    Source.create!(kind: "jira", key: "jira-reforma", window: "2d")
    Source.create!(kind: "slack", key: "slack-padaria", window: "2d")
    assert_equal [ "Fontes paradas, com a extensão desligada: Jira (card movido para Concluído). Elas não trazem esse sinal enquanto estiverem paradas. " \
      "Sem um sinal forte, o agente só propõe, em Revisão." ], notice.call

    Repository.create!(path: "/srv/receitas-demo")
    Source.create!(kind: "gcal", key: "agenda-da-padaria", window: "2d")
    granola = Source.create!(kind: "granola", key: "reunioes", window: "2d")
    assert_equal [ "Fontes paradas, com a extensão desligada: Jira (card movido para Concluído), Repositórios git (PR mesclado ou commit), " \
      "Google e Granola (reunião que aconteceu). Elas não trazem esses sinais enquanto estiverem paradas. Sem um sinal forte, o agente só propõe, em Revisão." ], notice.call

    turn_on "git_repos", "jira", "granola"
    assert_match "desligada: Google (reunião que aconteceu)", notice.call.sole, "Granola waits for its tools, so it brings none"
    granola.update!(read_tools: [ "mcp__conector__ler_reuniao" ])
    assert_empty notice.call, "a meeting comes from Granola"

    turn_off "jira"
    Source.find_by!(kind: "jira").update!(enabled: false)
    assert_empty notice.call, "one he switched off himself did not stop"
  end

  # P4-09 part B: a deliverable's rich done mark draws its closure like a close does (pick A of `sozinho`), and the win
  # it named leaves with the undo.
  test "draws the closure of a rich done mark, and hides its win once the mark is undone" do
    marked = mark_alone(:unattended, deliverables(:precos), evidences(:pr_receitas), how: "o PR do cardápio foi mesclado",
      outcome: "cardápio e preços na vitrine", win: "Cardápio de Natal publicado")
    win = deliverables(:precos).wins.sole

    get activity_done_alone_path
    assert_select "[data-closure] h2", "Fechamento · PROJ-92.2"
    assert_select "[data-closure] dd", text: "o PR do cardápio foi mesclado"
    assert_select "[data-closure] dd", text: /#{win.code}.*Cardápio de Natal publicado/m

    acting_as(:owner) { marked.undo }
    get activity_done_alone_path(evento: marked.id)
    assert_select "tr##{row(marked)} [data-undone]", "desfeito"
    assert_select "[data-closure] dt", { text: "Conquista", count: 0 }
  end

  test "shows no closure for a done mark that says nothing of how it went" do
    mark_alone(:agent, deliverables(:precos), evidences(:pr_receitas))

    get activity_done_alone_path
    assert_select "[data-closure]", 0
  end

  test "keeps a commit's words data in the closure, however they came" do
    mark_alone(:unattended, deliverables(:precos), evidences(:commit_cardapio),
      how: "commit na branch padrão: <script>alert(1)</script> Cardápio\u2028pronto")

    get activity_done_alone_path
    assert_no_broken_text
    assert_select "[data-closure] dd", text: /<script>alert\(1\)<\/script> Cardápio\u2028pronto/
  end

  test "reads the page in as many queries however many changes it lists" do
    # A watched task never closes alone (G-10), so the third is one of the owner's own, opened before the count.
    assadeiras = acting_as(:owner) { Task.open(title: "Lavar as assadeiras grandes") }
    close_alone(:agent, tasks(:forno), evidences(:forno_conferido))
    get activity_done_alone_path
    few = queries_in { get activity_done_alone_path }

    # Tasks that sit in no review item, so the shell's own counts read the same both times.
    [ tasks(:centeio), assadeiras ].each { close_alone(:agent, it, evidences(:reuniao_obra)) }
    many = queries_in { get activity_done_alone_path }

    assert_select "tbody tr", 3
    assert_equal few, many
  end

  test "links the page from Início and from the drawer" do
    get root_path
    assert_select "a[href=?][data-done-alone]", activity_done_alone_path

    assert_select "#activity a[href=?]", activity_done_alone_path, text: "O que o agente fez sozinho hoje"
  end

  test "gives each row an id of its own, never the id of the drawer's entry a live change replaces" do
    forno = close_alone(:agent, tasks(:forno), evidences(:forno_conferido))

    get activity_done_alone_path

    assert_select "tbody tr##{row(forno)}"
    assert_select "##{dom_id(forno)}", 0
  end

  private
    # The row's id: the drawer's live entry of the same event is `event_<id>`, which a live change replaces wherever it is.
    def row(event)
      dom_id(event, :done_alone)
    end

    def close_alone(who, task, evidence, prov: "doc", source: "SRC-0904", **closure)
      acting_as(who) { task.close(evidence:, prov:, source:, **closure) }
      task.events.where(action: "task_closed").order(:id).last
    end

    # A done mark made alone on a signal (P4-09), with the rich fields of part B when given.
    def mark_alone(who, deliverable, evidence, prov: "doc", source: "SRC-0904", **rich)
      acting_as(who) { deliverable.mark("feito", signal: evidence, prov:, source:, **rich) }
      deliverable.events.where(action: "deliverable_marked").order(:id).last
    end

    def rows_on_page
      get activity_done_alone_path
      css_select("tbody tr").map { it["data-done-alone"].to_i }
    end

    def done_alone_on_home
      get root_path
      css_select("a[data-done-alone]").sole["data-done-alone"].to_i
    end
end
