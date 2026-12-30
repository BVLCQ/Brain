require "test_helper"

# What a goal's export says (Goal#export_document), read on Monday 14 December 2026 (TaskTestHelper).
class Goal::ReportTest < ActiveSupport::TestCase
  include TaskTestHelper, ExportDocuments

  CODE = /\b(?:GOAL|PROJ|TASK|DEC|WIN|PROP|SRC)-\d/

  test "says how far the goal has come, with the progress the model computes" do
    told = goals(:sem_sustos).export_document
    projects, deliverables = blocks(told, "Projetos e entregáveis")

    assert_equal [ "Primeiro ponto sem sustos", "a loja que paga as contas não pode parar durante a reforma" ], [ told.title, told.intro ]
    assert_equal [ "Situação: ativo", "Progresso: 31% (2/5), peso 4/13", "Horizonte: 31/03/2027" ], blocks(told, "Como está").sole.items
    assert_equal [ [ "Reforma da loja", "ativo", "25% (1/3), peso 2/8" ], [ "Cardápio de Natal", "ativo", "40% (1/2), peso 2/5" ] ], projects.rows
    assert_equal [ [ "Planta da reforma aprovada", "Reforma da loja", "feito", "06/12/2026", "2" ],
      [ "Alvenaria da fachada", "Reforma da loja", "cancelado", "sem prazo", "1" ] ], deliverables.rows.first(2)
    assert_equal [ "Estado", 6 ], [ deliverables.columns[deliverables.filter], deliverables.rows.size ]
  end

  test "lists the decisions in force and the wins, the newest first" do
    acting_as(:owner) do
      old = Decision.make(title: "Manter o piso", decided_by: %w[ voce ], project: "PROJ-91")
      Decision.make(title: "Trocar o piso", rationale: "o antigo soltou", decided_by: %w[ voce ], project: "PROJ-91", supersedes: [ old.code ])
      Decision.make(title: "Fechar o cardápio", decided_by: %w[ marina-demo ], project: "PROJ-92", occurred_on: Date.new(2026, 12, 11))
      Win.record(title: "Receitas aprovadas", ref: "PROJ-92.1", result: "doze receitas", impact: "menos perda")
    end
    told = goals(:sem_sustos).export_document

    assert_equal [ [ "14/12/2026", "Trocar o piso", "o antigo soltou" ], [ "11/12/2026", "Fechar o cardápio", "" ] ], blocks(told, "Decisões").sole.rows
    assert_equal [ [ "14/12/2026", "Receitas aprovadas", "doze receitas", "menos perda" ] ], blocks(told, "Conquistas").sole.rows
  end

  test "leaves out the win of a task he only watches, which one of his own keeps" do
    acting_as(:owner) do
      Win.record(title: "Alvará da rua", ref: Task.open(title: "Acompanhar o alvará", list: "watching", project: "PROJ-91").code)
      Win.record(title: "Balcão pronto", ref: Task.open(title: "Montar o balcão", project: "PROJ-91").code)
    end
    told = goals(:sem_sustos).export_document

    assert_equal [ "Balcão pronto" ], blocks(told, "Conquistas").sole.rows.map(&:second)
    assert_no_match(/alvará/i, written(told))
  end

  test "leaves drafts out: what an agent proposes is in neither file" do
    acting_as(:agent) { Proposal.propose(kind: "mudar-plano", summary: "Separar a vitrine da reforma", target: "GOAL-91", prov: "observado", source: "SRC-0001") }

    assert_no_match(/Separar a vitrine/, written(goals(:sem_sustos).export_document))
  end

  test "writes its codes in the sources only, whatever a text names" do
    acting_as(:owner) do
      watched = Task.open(title: "Acompanhar o alvará", list: "watching", project: "PROJ-91")
      goals(:sem_sustos).revise(why: "o PROJ-91 depende de #{watched.code}")
      Decision.make(title: "Usar o forno do PROJ-91.3", decided_by: %w[ voce ], project: "PROJ-91")
    end
    told = goals(:sem_sustos).reload.export_document
    text, sources = Export::Markdown.new(told).to_s.split("## Fontes")

    assert_no_match CODE, text
    assert_includes text, "o Reforma da loja depende de um registro interno"
    assert_equal %w[ GOAL-91 PROJ-91 PROJ-91.1 ], sources.scan(/^- (\S+):/).flatten.first(3)
    assert_no_match(/alvará/i, written(told))
  end

  test "says so when there is nothing yet" do
    told = acting_as(:owner) { Goal.add(title: "Curso de confeitaria") }.export_document

    assert_nil told.intro
    assert_equal [ "Situação: ativo", "Progresso: —", "Horizonte: não definido" ], blocks(told, "Como está").sole.items
    assert_equal [ "Nenhum projeto ainda.", "Nenhum entregável ainda.", "Nenhuma decisão registrada.", "Nenhuma conquista registrada." ],
      told.sections.drop(1).flat_map(&:blocks).map(&:text)
  end

  test "is dated by the machine's zone" do
    travel_to Time.utc(2026, 12, 15, 1)

    { "UTC" => 15, "America/Sao_Paulo" => 14, "Pacific/Kiritimati" => 15 }.each do |zone, day|
      Current.zone = ActiveSupport::TimeZone[zone]
      assert_equal Date.new(2026, 12, day), goals(:sem_sustos).export_document.exported_on, zone
    end
  end

  test "writes both files of a goal whose texts are hostile" do
    title = HOSTILE.gsub(Brain::OneLine::BREAK, " ")
    acting_as(:owner) do
      goals(:sem_sustos).revise(title:, why: HOSTILE)
      projects(:reforma).revise(title:)
      Decision.make(title: HOSTILE, rationale: HOSTILE, decided_by: %w[ voce ], project: "PROJ-91")
    end
    told = goals(:sem_sustos).reload.export_document
    page = Nokogiri::HTML5(told.files(stylesheet: STYLESHEET).fetch("html"))

    assert_equal [ told.title, 2 ], [ page.at_css("h1").text, page.css("script").size ]
    assert_empty page.css("img")
    assert_equal told.data, JSON.parse(page.at_css("#export-data").text)
  end

  private
    def blocks(document, heading)
      document.sections.find { it.heading == heading }.blocks
    end

    def written(document)
      document.files(stylesheet: STYLESHEET).values.join
    end
end
