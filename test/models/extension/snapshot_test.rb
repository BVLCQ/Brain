require "test_helper"

# What Brain says of itself for a record of a package (P7-02, ADR-0030 item 36): every number and every list is the Core's own model's,
# with nothing he only watches, nothing nobody confirmed told as a fact, and the records it speaks of named among the sources.
class Extension::SnapshotTest < ActiveSupport::TestCase
  Snapshot = Extension::Snapshot

  setup { travel_to Time.zone.local(2026, 12, 11, 10) }

  test "says of a week what Conquistas says of it, whatever day of it is given" do
    week = Win::Weeks.new.then { |weeks| weeks.records(weeks.weeks.first) }
    assert_equal [ 1, 1, 1, 2 ], [ week.wins.reject { it.code == "WIN-0902" }.size, week.deliverables.size, week.closed.size, week.decisions.size ], "the fixtures have something to say"
    Win.find_by!(code: "WIN-0902").update_columns(delivered_on: "2026-12-14") # the Monday after
    others = Task.find_by!(code: "TASK-0903").tap { it.update_columns(status: "fechada") }
    Closure.insert!(Task.find_by!(code: "TASK-0906").closure.attributes.except("id").merge("task_id" => others.id))
    Deliverable.find_by!(code: "PROJ-91.1").update_columns(done_on: "2026-12-06") # the Sunday before

    %w[ 2026-12-07 2026-12-10 2026-12-13 ].each do |day|
      said = Snapshot.take("week", day)
      assert_equal [ "2026-12-07", "Semana 50 · 07/12 a 13/12/2026" ], [ said.subject, said.title ], day
      assert_equal [ "Conquistas: 1", "Entregáveis concluídos: 1", "Tarefas que fechei: 1", "Decisões: 2" ], list(said, "Números"), day
      assert_equal [ [ "09/12/2026", "Farinha de trigo garantida para dezembro", "Estoque do moinho para o mês inteiro", "Nenhum dia sem pão na semana do Natal" ] ], rows(said, "Conquistas")
      assert_equal [ [ "09/12/2026", "Receitas de Natal testadas", "Cardápio de Natal" ] ], rows(said, "Entregáveis")
      assert_equal [ [ "09/12/2026", "Comprar farinha de trigo", "" ] ], rows(said, "Tarefas feitas")
      assert_equal [ [ "10/12/2026", "Usar um forno misto, a lenha e a gás", "em vigor", "Assa o pão de fermentação natural e dá conta dos doces de Natal." ],
        [ "08/12/2026", "Fechar às 14h na véspera de Natal", "em vigor", "" ] ], rows(said, "Decisões")
      assert_equal %w[ DEC-0902 DEC-0903 PROJ-92 PROJ-92.1 TASK-0906 WIN-0901 ], codes(said)
    end
  end

  test "says of a month every day of it and none of another" do
    { "2026-12-01" => "2026-11-30", "2026-12-31" => "2027-01-01" }.each do |inside, outside|
      Win.find_by!(code: "WIN-0901").update_columns(delivered_on: inside)
      Win.find_by!(code: "WIN-0902").update_columns(delivered_on: outside)
      said = Snapshot.take("month", "2026-12-11")
      assert_equal [ "2026-12-01", "Recap de dezembro de 2026", [ "Farinha de trigo garantida para dezembro" ] ], [ said.subject, said.title, rows(said, "Conquistas").map(&:second) ], inside
    end
    assert_equal "Recap de março de 2024", Snapshot.take("month", "2024-03-31").title
  end

  test "says of a period its first day, its last and those between, and of a day alone" do
    Win.find_by!(code: "WIN-0902").update_columns(delivered_on: "2026-12-10")
    wins = ->(from, to) { rows(Snapshot.take("period", from, to), "Conquistas").map(&:first) }

    assert_equal [ %w[ 10/12/2026 09/12/2026 ], %w[ 09/12/2026 ], %w[ 10/12/2026 ], [] ],
      [ wins.("2026-12-09", "2026-12-10"), wins.("2026-12-09", "2026-12-09"), wins.("2026-12-10", "2027-01-31"), wins.("2026-12-11", "2026-12-31") ]
    said = Snapshot.take("period", "2026-12-01", "2027-01-31")
    assert_equal [ "2026-12-01", "Período de 01/12/2026 a 31/01/2027", false ], [ said.subject, said.title, said.future? ]
    assert_predicate Snapshot.take("period", "2026-12-12", "2026-12-31"), :future?
  end

  test "takes the agent's text of the same days, whole or cut at a line, and says who wrote it" do
    turn_on "reports"
    assert_nil Snapshot.take("week", "2026-12-11").to_h(text: "week")["text"], "the one there is, is of another week"
    assert_nil Snapshot.take("week", "2026-12-14").to_h["text"], "nobody asked for it"
    assert_equal({ "day" => "2026-12-14", "body" => narratives(:semana).body.strip }, Snapshot.take("week", "2026-12-14").to_h(text: "week")["text"].except("titles"), "an older one says no name")

    long = "#{"x" * 60}\n" * 400
    acting_as(:agent) { Narrative.write(kind: "recap", body: long, prov: "observado", occurred_on: Date.new(2026, 12, 31)) }
    text = Snapshot.take("month", "2026-12-01").to_h(text: "recap")["text"]
    assert_equal [ "2026-12-31", "agent", true ], text.values_at("day", "by", "cut")
    assert_operator text["body"].size, :<=, Snapshot::TEXT
    assert_equal [ "x" * 60 ], text["body"].lines(chomp: true).uniq, "no line is cut in two"
    acting_as(:agent) { Narrative.write(kind: "recap", body: "\n#{"x" * 30_000}", prov: "observado", occurred_on: Date.new(2026, 12, 31)) }
    assert_equal Snapshot::TEXT, Snapshot.take("month", "2026-12-01").to_h(text: "recap").dig("text", "body").size, "a text of one line is cut in it, and is not lost"
  end

  test "cuts a text where most of it stays: at a line, at a space, and never inside a character" do
    turn_on "reports"
    limit, family = Snapshot::TEXT, "👩‍👩‍👧‍👦"
    cut = lambda do |body|
      acting_as(:agent) { Narrative.write(kind: "recap", body:, prov: "observado", occurred_on: Date.new(2026, 12, 1)) }
      Snapshot.take("month", "2026-12-01").to_h(text: "recap")["text"].values_at("body", "cut")
    end

    assert_equal [ "Resumo do mês\n#{"x" * (limit - 14)}", true ], cut.("Resumo do mês\n#{"x" * 30_000}"), "a short line first is not all of it"
    assert_equal [ "x" * 15_000, true ], cut.("#{"x" * 15_000}\n#{"y" * 15_000}")
    assert_equal [ ([ "TASK-0901" ] * 2_000).join(" "), true ], cut.(([ "TASK-0901" ] * 2_100).join(" ")), "half a code is another record's"
    assert_equal [ "xy" + family * ((limit - 2) / family.size), true ], cut.("xy" + family * 4_000)
    assert_equal [ "x" * limit, nil ], cut.("x" * limit)
  end

  test "keeps the title of what the agent's text names, but of what he only watches and of what nobody confirmed" do
    turn_on "reports"
    Win.find_by!(code: "WIN-0902").update_columns(ref_type: "Task", ref_id: Task.find_by!(code: "TASK-0904").id)
    acting_as(:agent) { Narrative.write(kind: "week", prov: "observado", body: "PROJ-91, `task-0901`, WIN-0901, TASK-0904, WIN-0902, PROP-0901 e TASK-9999") }

    assert_equal({ "PROJ-91" => "Reforma da loja", "TASK-0901" => Task.find_by!(code: "TASK-0901").title, "WIN-0901" => Win.find_by!(code: "WIN-0901").title },
      Snapshot.take("week", "2026-12-11").to_h(text: "week").dig("text", "titles"))
  end

  test "offers the weeks and the months there are, the running one first, across a year's end" do
    travel_to Time.zone.local(2027, 1, 2, 10)
    assert_equal [ [ "Semana 53 · 28/12 a 03/01/2027", "2026-12-28" ], [ "Semana 52 · 21/12 a 27/12/2026", "2026-12-21" ] ], Snapshot.offered("week").first(2)
    assert_equal 4, Snapshot.offered("week").size
    assert_equal [ [ "janeiro de 2027", "2027-01-01" ], [ "dezembro de 2026", "2026-12-01" ] ], Snapshot.offered("month")
    assert_equal Project.order(:id).map { [ "#{it.code} · #{it.title}", it.code ] }.sort, Snapshot.offered("project").sort
    assert_equal [ false, true ], [ "2027-01-03", "2027-01-04" ].map { Snapshot.take("week", it).future? }
  end

  test "says of a project what its page says" do
    project = Project.find_by!(code: "PROJ-91")
    said = Snapshot.take("project", "PROJ-91")

    assert_equal [ "PROJ-91", "Projeto · Reforma da loja" ], [ said.subject, said.title ]
    assert_equal [ "Estado: ativo", "Progresso: #{project.progress.label}", "Saúde: #{project.health.label}", "Objetivo: #{project.goal.title}" ], list(said, "Como está")
    assert_equal project.plan_deliverables.map(&:title), rows(said, "Entregáveis").map(&:first)
    assert_equal [ "Planta da reforma aprovada", "feito", "06/12/2026", "2" ], rows(said, "Entregáveis").first
    assert_equal project.tasks.active.order(:code).map { [ it.title, it.owner.name ] }, rows(said, "Tarefas em aberto").map { it.first(2) }
    assert_includes codes(said), project.goal.code

    Decision.where(code: %w[ DEC-0901 DEC-0902 ]).update_all(project_id: project.id)
    assert_equal [ Decision.find_by!(code: "DEC-0902").title ], rows(Snapshot.take("project", "PROJ-91"), "Decisões").map(&:second), "of those in force"
  end

  test "says of a person what their page says, by any slug they had, and nothing of who they are" do
    page = Person::Page.new("caio-demo")
    said = Snapshot.take("person", "caio-demo")

    assert_equal [ "caio-demo", "Pessoa · #{page.person.name}" ], [ said.subject, said.title ]
    assert_equal page.owes_me.map(&:title), rows(said, "O que me deve").map(&:first)
    assert_equal page.i_owe.map(&:title), rows(said, "O que eu devo").map(&:first)
    assert_equal page.decisions.map(&:title), rows(said, "Decisões").map(&:second)
    assert_equal page.projects.map(&:title).sort, rows(said, "Projetos").map(&:first).sort
    assert_not_empty page.owes_me
    Person.find_by!(slug: "caio-demo").update_columns(email: "caio-demo@forno.example")
    assert_no_match(/forno\.example/, Snapshot.take("person", "caio-demo").to_h.to_json)

    Person.find_by!(slug: "caio-demo").update_columns(merged_into_id: Person.find_by!(slug: "sonia-demo").id)
    assert_equal "sonia-demo", Snapshot.take("person", "caio-demo").subject
  end

  test "says of the whole what Início and Planejamento say" do
    said, counts, goals = Snapshot.take("overview"), Counts.new, PlanningTree.new.goals

    assert_equal [ nil, "Retrato do painel" ], [ said.subject, said.title ]
    assert_equal [ counts.mine_open, counts.mine_overdue, counts.mine_due_7d, counts.waiting_open, counts.wins_30d, counts.decisions_30d ], list(said, "Números").map { it[/\d+\z/].to_i }
    assert_equal goals.map { [ it.title, it.progress.label, it.health.label ] }, rows(said, "Objetivos").map { it.values_at(0, 2, 3) }
    assert_equal goals.map(&:id).sort, codes(said)
  end

  test "leaves out what he only watches, and says when nobody confirmed a day" do
    watched = Task.find_by!(code: "TASK-0906").tap { it.update_columns(list: "watching", project_id: Project.find_by!(code: "PROJ-91").id) }
    open = Task.find_by!(code: "TASK-0903").tap { it.update_columns(due_on: "2026-12-18", due_suggested: true) }

    assert_empty rows(Snapshot.take("week", "2026-12-11"), "Conquistas").map(&:second) & [ "Farinha de trigo garantida para dezembro" ]
    project = Snapshot.take("project", "PROJ-91")
    assert_empty rows(project, "Conquistas")
    assert_equal [ [ open.title, open.owner.name, "18/12/2026 · sugerido" ] ], rows(project, "Tarefas em aberto").select { it.first == open.title }
    watched.update_columns(status: "aberta")
    assert_not_includes rows(Snapshot.take("project", "PROJ-91"), "Tarefas em aberto").map(&:first), watched.title
    Task.find_by!(code: "TASK-0903").update_columns(list: "watching")
    assert_not_includes rows(Snapshot.take("person", "caio-demo"), "O que me deve").map(&:first), open.title
  end

  test "says, on a person's and on a project's, that what he only watches is not in it, whether there is any or not" do
    unsaid, said = [ "Decisões", "Projetos", "Como está", "Entregáveis" ], "O que eu só acompanho não entra aqui."
    { [ "person", "caio-demo" ] => [ "O que me deve", "O que eu devo" ], [ "project", "PROJ-91" ] => [ "Tarefas em aberto", "Conquistas" ] }.each do |of, headings|
      before = lines_by_heading(Snapshot.take(*of))
      assert_equal headings, before.select { |_, lines| lines.last == said }.keys, "at the end of each section that leaves some out"
      assert_empty before.slice(*unsaid).values.flatten & [ said ]
    end

    Task.where(owner: Person.find_by!(slug: "caio-demo")).update_all(list: "watching")
    assert_equal [ "Nada nesta seção.", said ], lines_by_heading(Snapshot.take("person", "caio-demo"))["O que me deve"]
    assert_no_match said, Snapshot.take("week", "2026-12-11").to_h.to_json
  end

  test "has a line for a section with nothing, and says how many a long one leaves out" do
    said = Snapshot.take("week", "2020-01-01").to_h
    assert_equal [ "Nada nesta seção." ], said["sections"].drop(1).flat_map { it["blocks"] }.map { it["paragraph"] }.uniq
    assert_empty said["sources"]

    task = Task.find_by!(code: "TASK-0903")
    101.times { |n| Task.insert!(task.attributes.except("id").merge("code" => "TASK-5#{n.to_s.rjust(3, "0")}", "title" => "Pedra #{n} #{"x" * 400}")) }
    owes = section(Snapshot.take("project", "PROJ-91"), "Tarefas em aberto")
    assert_equal [ 100, "E mais #{Project.find_by!(code: "PROJ-91").tasks.active.count - 100}, que não estão aqui." ], [ owes.first.dig("table", "rows").size, owes.second["paragraph"] ]
    assert_equal 300, owes.first.dig("table", "rows").last.first.size
    assert_operator codes(Snapshot.take("project", "PROJ-91")).size, :<=, 110, "the sources are those of the rows it has"
  end

  private
    def section(said, heading) = said.to_h["sections"].find { it["heading"] == heading }["blocks"]
    def list(said, heading) = section(said, heading).sole["list"]
    def lines_by_heading(said) = said.to_h["sections"].to_h { |section| [ section["heading"], section["blocks"].filter_map { it["paragraph"] } ] }
    def rows(said, heading) = section(said, heading).first.dig("table", "rows") || []
    def codes(said) = said.to_h["sources"].map(&:first).sort
end
