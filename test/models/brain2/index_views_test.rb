require "test_helper"

# Brain 2's index tables as SQL views over Brain's own tables (P4-04a, spec/02 §3): each view answers what Brain 2's
# table answered, on the bakery's fixtures and on a fresh database. They are read through SQL as their readers do;
# fixtures are committed (no transaction), so a second connection sees them too, as Brain2::Index's read-only one does.
class Brain2::IndexViewsTest < ActiveSupport::TestCase
  self.use_transactional_tests = false

  test "answers Brain 2's actions view with the bakery's tasks" do
    forno = row("SELECT * FROM actions WHERE id = 'TASK-0901'")

    assert_equal({ "id" => "TASK-0901", "title" => "Conferir o forno a lenha", "owner" => "voce", "list" => "mine",
      "status" => "aberta", "due" => "2026-12-18", "due_suggested" => 0, "priority" => "alta", "parked" => 0,
      "project" => nil, "deliverable" => nil, "opened" => "2026-12-01", "closed" => nil, "last_activity" => "2026-12-01",
      "source" => "painel", "prov" => "declarado", "is_open" => 1, "is_overdue" => 1, "is_blocked" => 0 }, forno)
    assert_equal %w[ id title owner list status due due_suggested priority parked project deliverable opened closed
      last_activity source prov is_open is_overdue is_blocked ], forno.keys, "Brain 2's actions columns, in their order"
  end

  test "answers the actions view's project through the deliverable and marks the blocked and the parked ones" do
    orcamento = row("SELECT * FROM actions WHERE id = 'TASK-0903'")
    forno_novo = row("SELECT * FROM actions WHERE id = 'TASK-0902'")
    centeio = row("SELECT * FROM actions WHERE id = 'TASK-0905'")

    assert_equal("PROJ-91", orcamento["project"], "the task's own project")
    assert_equal("PROJ-91", forno_novo["project"], "a deliverable's task names the deliverable's project")
    assert_equal("PROJ-91.3", forno_novo["deliverable"])
    assert_equal(1, forno_novo["is_blocked"], "blocked by TASK-0903, which is open")
    assert_equal(0, orcamento["is_blocked"], "the blocker itself is not blocked")
    assert_equal(0, centeio["is_overdue"], "parked ('depois') never runs late, as Brain 2's overdue did not")
    assert_equal(1, orcamento["is_overdue"])
  end

  test "answers the actions view's closed with the closure's day, and the drop's for a dropped one" do
    farinha, vitrine = rows("SELECT * FROM actions WHERE id IN ('TASK-0906', 'TASK-0907') ORDER BY id")

    assert_equal({ "id" => "TASK-0906", "is_open" => 0, "is_overdue" => 0, "closed" => "2026-12-09" }, farinha.slice("id", "is_open", "is_overdue", "closed"))
    assert_equal({ "id" => "TASK-0907", "is_open" => 0, "closed" => nil }, vitrine.slice("id", "is_open", "closed"),
      "no drop event, no closed day: Brain 2's index held the fold's word, and nothing folded here")
  end

  test "answers Brain 2's deliveries view with whatever the win cites, by its code" do
    farinha, vitrine = rows("SELECT * FROM deliveries ORDER BY id")

    assert_equal({ "id" => "WIN-0901", "title" => "Farinha de trigo garantida para dezembro", "date" => "2026-12-09",
      "ref" => "TASK-0906", "result" => "Estoque do moinho para o mês inteiro", "impact" => "Nenhum dia sem pão na semana do Natal",
      "source" => "painel", "prov" => "declarado" }, farinha)
    assert_equal("WIN-0902", vitrine["id"])
    assert_nil vitrine["ref"], "a win that cites nothing keeps Brain 2's null"
  end

  test "answers Brain 2's aliases view with the folded alias and the slug it answers to" do
    assert_equal({ "mari-demo" => [ "marina-demo" ], "chef-demo" => [ "heitor-demo", "marina-demo" ],
      "sonia-demo contadora" => [ "sonia-demo" ] }, rows("SELECT * FROM aliases")
      .group_by { it["alias_fold"] }.transform_values { it.map { it["person_id"] }.sort })
  end

  test "answers Brain 2's planning view with the tree's progress by weight" do
    planta = row("SELECT * FROM planning WHERE id = 'PROJ-91.1'")
    reforma = row("SELECT * FROM planning WHERE id = 'PROJ-91'")
    segundo_ponto = row("SELECT * FROM planning WHERE id = 'GOAL-93'")

    assert_equal({ "id" => "PROJ-91.1", "kind" => "deliverable", "parent" => "PROJ-91", "title" => "Planta da reforma aprovada",
      "status" => "feito", "due" => "2026-12-06", "done" => "2026-12-05", "weight" => 2, "progress" => 1 }, planta)
    assert_equal({ "id" => "PROJ-91", "kind" => "project", "parent" => "GOAL-91", "status" => "ativo", "due" => nil, "done" => nil,
      "weight" => nil }, reforma.slice("id", "kind", "parent", "status", "due", "done", "weight"))
    assert_in_delta 2 / 8.0, reforma["progress"], 1e-12, "weight 2 done of the 8 not cancelled"
    assert_nil segundo_ponto["progress"], "no deliverables, no progress: Brain 2's null"
    assert_equal "GOAL-93", row("SELECT * FROM planning WHERE id = 'PROJ-94'")["parent"], "a project's parent is its goal"
  end

  test "answers Brain 2's processes view with the hours its recurrence and executors make" do
    levain, caixa = rows("SELECT * FROM processes ORDER BY id")

    assert_equal({ "id" => "PROC-0091", "title" => "Alimentar o levain", "area" => "producao" }, levain.slice("id", "title", "area"))
    assert_in_delta 21.0, levain["hours_month"], 1e-9, "21 runs × half an hour × two executors"
    assert_in_delta 6.0, caixa["hours_month"], 1e-9, "8 a month × three quarters of an hour, alone"
    assert_equal({ "io" => nil }, JSON.parse(caixa["data"]), "Brain 2's data dict, as Brain keeps the facts")
  end

  test "answers Brain 2's opportunities view with the ICE its scores make" do
    encomendas = row("SELECT * FROM opportunities WHERE id = 'OPP-0091'")
    levain = row("SELECT * FROM opportunities WHERE id = 'OPP-0092'")

    assert_equal({ "id" => "OPP-0091", "title" => "Encomendas de Natal por mensagem", "area" => "atendimento", "status" => "triagem",
      "ice" => nil, "ice_suggested" => 0 }, encomendas.slice("id", "title", "area", "status", "ice", "ice_suggested"))
    assert_equal({ "id" => "OPP-0092", "status" => "priorizada", "ice" => 60, "ice_suggested" => 1 }, levain.slice("id", "status", "ice", "ice_suggested"))
    assert_equal({ "problem" => "o levain passa do ponto quando ninguém lembra de alimentar", "suggestion" => nil, "gain" => nil },
      JSON.parse(levain["data"]))
  end

  test "answers Brain 2's edges view with what points at what" do
    edges = rows("SELECT src, rel, dst FROM edges ORDER BY rel, src, dst")

    assert_includes edges, { "src" => "DEC-0902", "rel" => "decided_by", "dst" => "caio-demo" }
    assert_includes edges, { "src" => "TASK-0908", "rel" => "person", "dst" => "marina-demo" }
    assert_includes edges, { "src" => "TASK-0902", "rel" => "owner", "dst" => "voce" }
    assert_includes edges, { "src" => "TASK-0902", "rel" => "project", "dst" => "PROJ-91" }
    assert_includes edges, { "src" => "TASK-0908", "rel" => "project", "dst" => "PROJ-92" }
    assert_includes edges, { "src" => "TASK-0902", "rel" => "blocked_by", "dst" => "TASK-0903" }
    assert_includes edges, { "src" => "TASK-0903", "rel" => "unblocks", "dst" => "TASK-0902" }
    assert_includes edges, { "src" => "WIN-0901", "rel" => "action", "dst" => "TASK-0906" }
    assert_includes edges, { "src" => "DEC-0902", "rel" => "supersedes", "dst" => "DEC-0901" }
    assert_includes edges, { "src" => "SRC-0901", "rel" => "artifact_person", "dst" => "caio-demo" }
    assert_includes edges, { "src" => "SRC-0901", "rel" => "artifact_project", "dst" => "PROJ-91" }
    assert_includes edges, { "src" => "OPP-0092", "rel" => "opp_process", "dst" => "PROC-0091" }
    assert_includes edges, { "src" => "OPP-0092", "rel" => "opp_area", "dst" => "producao" }
  end

  test "answers empty on a database built from the schema, and comes out of db/schema.rb" do
    scratch = Rails.root.join("tmp/index_views-#{Process.pid}-#{SecureRandom.hex(4)}.sqlite3")
    connected = ActiveRecord::Base.connection_db_config
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: scratch.to_s)
    ActiveRecord::Tasks::DatabaseTasks.load_schema(ActiveRecord::Base.connection_db_config)

    views = %w[ actions deliveries aliases planning processes opportunities edges ]
    assert_equal views.sort, ActiveRecord::Base.connection.select_values(
      "SELECT name FROM sqlite_master WHERE type = 'view' ORDER BY name"), "the schema carries the views"
    views.each do |view|
      assert_empty ActiveRecord::Base.connection.select_all("SELECT * FROM #{view}").to_a, "#{view} answers empty"
    end
  ensure
    ActiveRecord::Base.establish_connection(connected)
    FileUtils.rm_f(Dir["#{scratch}*"])
  end

  private
    def rows(sql)
      ActiveRecord::Base.connection.select_all(sql).to_a
    end

    def row(sql)
      rows(sql).sole
    end
end
