require "test_helper"

# Início, the Cockpit (spec/04 §4, E-08; the owner's pick A of `inicio`), read-only on the bakery: Seu dia, Precisa de
# você with the first item open and its gate shown, the three numbers, the week, recent wins, the goals and what the
# agent did alone, every part from the Cockpit, and the agent's text escaped.
class HomePageTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone, QueryCounting

  test "asks for the owner's session before showing the Cockpit" do
    get root_path

    assert_response :unauthorized
    assert_select "[data-brief], [data-needs], [data-numbers]", count: 0
  end

  test "renders every block of the Cockpit, with one h1 and no missing value" do
    sign_in_as_owner
    get root_path

    assert_response :success
    assert_select "h1", count: 1, text: "Início"
    assert_select "header p", text: "Hoje, seg 14/12. O que importa, o que espera você e como estão seus objetivos."
    %w[ data-brief data-needs data-numbers data-agenda data-wins data-goals data-done-alone ].each { assert_select "[#{it}]", count: 1 }
    assert_equal [ "Seu dia", "Precisa de você", "Hoje e próximos 7 dias", "Conquistas recentes", "Objetivos" ],
      css_select("main h2").map { it.text.squish.sub(/ \d+\z/, "") }
    assert_no_broken_text
  end

  test "renders today's brief through agent_text, with tags from the data" do
    sign_in_as_owner
    get root_path

    assert_select "[data-brief]" do
      assert_select "h3", text: "Hoje"
      assert_select "a.b-code[href=?][title=?]", "/tarefas/TASK-0908", "Fechar o cardápio de Natal · venceu há 2d", text: /TASK-0908/
      assert_select ".badge-error", text: "venceu há 2d"
    end
  end

  test "escapes an untrusted brief and keeps a line with a code span left open as text" do
    write_brief file_fixture("agent_text/untrusted.md").read + "\n## Quebrado\n- `TASK-0908 sem fechar\n"
    sign_in_as_owner
    get root_path

    assert_select "[data-brief]" do
      assert_select "script, img, iframe, b, i", count: 0
      assert_select "li", text: "`TASK-0908 sem fechar"
      assert_select "li a", text: /TASK-9999/, count: 0
    end
    assert_includes response.body, "&lt;script&gt;alert(&quot;brief&quot;)&lt;/script&gt;"
    assert_not_includes response.body, "<script>alert("
  end

  test "says when the agent wrote no brief today" do
    Narrative.where(written_on: Date.new(2026, 12, 14)).delete_all
    sign_in_as_owner
    get root_path

    assert_select "[data-brief] p", text: /ainda não escreveu o resumo de hoje/
    assert_select "[data-brief] [data-agent-text]", count: 0
  end

  test "opens the first item of the review queue with its decision inline, and lists the others in one line with theirs" do
    sign_in_as_owner
    get root_path
    codes = ReviewQueue.new.top(5).map(&:code)

    assert_select "[data-needs]" do
      assert_select "[data-needs-total]", text: ReviewQueue.new.total.to_s
      assert_select "article[data-expanded][data-need=?][data-gate=confirm]", codes.first do
        assert_select "h3", text: "“#{proposals(:reestimar_forno_novo).summary}”"
        assert_select "a.b-code[href=?]", "/revisao/#{codes.first}"
        assert_select "*", text: /Se aceitar:/
        assert_select "a[href=?]", "/revisao/#{codes.first}", text: "Decidir em Revisão"
        assert_select "p", text: /Evidência:\s+SRC-0001/
        assert_select "a[href=?]", "/documentos/SRC-0001", count: 0
      end
      assert_equal codes.drop(1), css_select("li[data-need]").map { it["data-need"] }
      assert_select "article[data-expanded] form[data-review-accept=?][action=?]", codes.first, "/revisao/#{codes.first}/aceite"
      assert_select "article[data-expanded] form[action=?] button[aria-keyshortcuts=x]", "/revisao/#{codes.first}/rejeicao", text: "Rejeitar"
      assert_select "li[data-need=PROP-0902] form[action=?] button", "/revisao/PROP-0902/aceite", text: "Aceitar"
      assert_select "li[data-need=PROP-0904] a[href=?]", "/revisao?item=PROP-0904", text: "Ver conteúdo"
      assert_select "li[data-need=PROP-0904] form", count: 0
      assert_select "li[data-need=ASK-0901] a[href=?]", "/revisao/ASK-0901", text: "Responder"
    end
  end

  test "links the first item's source when Brain holds that original" do
    proposals(:reestimar_forno_novo).update_column(:source, "SRC-0901")
    sign_in_as_owner
    get root_path

    assert_select "article[data-expanded] a.b-code[href=?]", "/documentos/SRC-0901", text: "SRC-0901"
  end

  test "shows a door's exact payload and a question's options as the first item's gate" do
    Proposal.where(code: %w[ PROP-0901 PROP-0902 ]).delete_all
    sign_in_as_owner
    get root_path

    assert_select "article[data-expanded][data-gate=exact_payload] [data-payload]", text: /Atalho para duplicar uma tarefa/

    Proposal.where(code: "PROP-0904").delete_all
    get root_path

    assert_select "article[data-expanded][data-gate=answer]" do
      assert_equal [ "“caio-demo”", "“outra pessoa”", "“não sei”" ], css_select("[data-answer-option]").map { it.text.squish }
      assert_select "form[action=?] button[aria-keyshortcuts=r]", "/revisao/ASK-0901/resposta", text: "Responder"
    end
  end

  test "lists a duplicate pair with no code chip, opening Revisão with the pair open, and Unir through the dialog" do
    # The fixture's open permissao question (ASK-0904) takes one of the five slots "Precisa de você" shows; without
    # it the pair is the queue's fifth item again.
    Question.where(code: "ASK-0904").delete_all
    acting_as(:owner) { Task.open(title: "Limpar o forno a lenha") }
    sign_in_as_owner
    get root_path

    assert_select "li[data-need='DUPE:TASK-0001:TASK-0901']" do
      assert_select ".b-code", count: 0
      assert_select "a[href=?]", "/revisao?item=DUPE%3ATASK-0001%3ATASK-0901", text: /TASK-0001 \(Limpar o forno a lenha\)/
      assert_select "form[action=?] input[name=into][value=TASK-0001]", "/tarefas/TASK-0901/unificacao"
      assert_select "form[action=?] input[name='gate[ticket]']", "/tarefas/TASK-0901/unificacao", count: 0
    end
  end

  test "says nothing waits for the owner when the queue is empty" do
    Proposal.update_all(status: "obsoleta")
    Question.update_all(status: "descartada")
    sign_in_as_owner
    get root_path

    assert_select "[data-needs-empty]", text: /Nada esperando você/
    assert_select "[data-needs-total]", count: 0
  end

  test "shows the three numbers, each opening Tarefas on its filter" do
    sign_in_as_owner
    get root_path

    assert_select "[data-numbers] a.stat", count: 3
    { mine_open: [ "abertas", "3" ], mine_overdue: [ "atrasadas", "1" ], waiting_open: [ "outros", "1" ] }.each do |key, (filter, value)|
      assert_select "a.stat[data-number=?][href=?]", key.to_s, "/tarefas?filtro=#{filter}" do
        assert_select ".stat-value", text: value
      end
    end
    assert_select "a[data-number=mine_overdue] .stat-value.text-error"

    get tasks_path(filtro: "abertas")
    assert_select "[data-column] [data-card]", count: 3
  end

  test "lists today and the next seven days, the late with how late" do
    sign_in_as_owner
    get root_path

    assert_equal Cockpit.new.agenda.map(&:id), css_select("[data-agenda-item]").map { it["data-agenda-item"] }
    assert_select "[data-agenda-item=TASK-0908]", text: /venceu há 2 dias/
    assert_select "[data-agenda-item='PROJ-91.3'] a.b-code[href=?]", "/planejamento/PROJ-91.3"
    assert_select "[data-agenda-item=TASK-0901]", text: /sex 18\/12/
  end

  test "lists recent wins and the goals with their ring, health and next step" do
    sign_in_as_owner
    get root_path

    assert_equal Cockpit.new.recent_wins.map(&:id), css_select("[data-win]").map { it["data-win"] }
    assert_select "[data-goal=GOAL-91][href=?]", "/planejamento/GOAL-91" do
      assert_select ".radial-progress[aria-valuenow='31']", text: "31%"
      assert_select ".badge-warning", text: "em risco"
      assert_select "*", text: /PROJ-92.2 venceu há 1d/
    end
    assert_select "[data-goal=GOAL-93] .radial-progress", text: "—"
  end

  test "links to what the agent did alone today, with the count" do
    sign_in_as_owner
    get root_path

    assert_select "a[data-done-alone][href=?]", "/atividade/hoje", text: /O agente não fez nada sozinho hoje/
  end

  test "renders the same page for any number of tasks and codes in the brief" do
    sign_in_as_owner
    before = queries_in { get root_path }
    assert_operator before, :>, 0

    acting_as(:owner) { [ "Assar broas", "Fatiar pão de forma" ].each { Task.open(title: it, due_on: "2026-12-16") } }
    write_brief "## Hoje\n- TASK-0901 TASK-0902 TASK-0905 TASK-0001 TASK-0002"

    assert_equal before, queries_in { get root_path }
  end

  # The sidebar's Revisão badge and Precisa de você read the same queue, so its duplicate scan, which compares the open
  # tasks pair by pair, runs once a page (P2-15).
  test "reads the review queue once for the badge and Precisa de você" do
    sign_in_as_owner
    scans = 0
    counter = ->(*, payload) { scans += 1 if payload[:sql].start_with?(%(SELECT "tasks"."id", "tasks"."code", "tasks"."title", "tasks"."link")) }

    ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { get root_path }

    assert_response :success
    assert_equal 1, scans
  end

  # Início's budget (docs/reports/phase-2.md): the queries it asks do not grow with the data, and stay under this.
  test "asks no more queries than its budget" do
    sign_in_as_owner

    assert_operator queries_in { get root_path }, :<=, 90
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def write_brief(body)
      acting_as(:agent) { Narrative.write(kind: "brief", body:, prov: "observado") }
    end
end
