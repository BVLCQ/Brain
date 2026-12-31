require "test_helper"

# Portfólio in the browser's requests (spec/04 §4, P2-13; K-02, U15, O-01): area 5 of the sidebar while the `processes`
# and `opportunities` extensions are on, its tabs, an opportunity's and a process's own pages, and a goal's "Do
# Portfólio" tab. Each page has one h1, escapes the records' text, answers 404 for a code it does not hold and while
# its extension is off, and refuses an agent's token before any query.
class PortfolioPagesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, QueryCounting

  TABS = %w[ /portfolio /portfolio?aba=oportunidades /portfolio/processos /portfolio?aba=matriz /portfolio?aba=mapa /portfolio?aba=areas ].freeze

  setup do
    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_on
    end
    get dev_session_path
  end

  test "puts Portfólio in the sidebar with key 5, between Planejamento and Documentos" do
    get "/portfolio"

    assert_select "nav[aria-label=?]", "Áreas" do
      assert_select "a[href='/portfolio'][aria-current=page] [data-nav-number]", text: "5"
    end
    numbered = css_select("nav[aria-label='Áreas'] a [data-nav-number]").map { it.text.strip }
    assert_equal %w[ 1 2 3 4 5 6 7 ], numbered
  end

  test "renders every tab and both record pages with one h1, its tabs and no broken text" do
    [ *TABS, "/portfolio/OPP-0092", "/portfolio/opp-91", "/portfolio/processos/PROC-0091", "/portfolio/processos?proc=PROC-0092" ].each do |path|
      get path

      assert_response :success, path
      assert_select "h1", { count: 1, text: "Portfólio" }, path
      assert_no_broken_text response.body, path
    end

    TABS.each do |path|
      get path
      assert_select "[data-portfolio-tabs] a", count: 6
      assert_select "[data-portfolio-tabs] a[aria-current=page][href=?]", path, count: 1
    end
  end

  test "shows the numbers, the funnel landing on the board, and the cuts by process, area and goal" do
    acting_as(:owner) { opportunities_opportunities(:levain_automatico).revise(goal: "GOAL-91", hours_saved: 4.5) }
    get "/portfolio"

    assert_select "[data-portfolio-number=opportunities] .stat-value", text: "2"
    assert_select "[data-portfolio-number=gain_hours] .stat-value", text: "4,5 h/mês"
    assert_select "[data-portfolio-number=hours_per_month] .stat-value", text: "27 h/mês"
    assert_select "[data-funnel] a[data-funnel-stage]", count: 7
    assert_select "a[data-funnel-stage=priorizada][href=?]", "/portfolio?aba=oportunidades&etapa=priorizada#etapa-priorizada" do
      assert_select "span", text: "1"
    end
    assert_select "[data-funnel-laterals] a[data-funnel-stage]", count: 2
    assert_select "[data-by-process] [data-process=PROC-0091]", text: /Alimentar o levain.*1 oport\..*21 h\/mês/m
    assert_select "[data-by-area] a[data-area=producao][href=?]", "/portfolio?aba=oportunidades&area=producao"
    assert_select "[data-by-goal] [data-goal=GOAL-91] a[href='/planejamento/GOAL-91']", count: 2
    assert_select "[data-by-goal] [data-goal=none] b", text: "1"
  end

  test "shows a process whose hours are not computed as such in the cut by process, never as zero" do
    process = acting_as(:owner) do
      Processes::Process.add(title: "Bolo de encomenda", area: "producao", owner: "heitor-demo", recurrence: "semanal")
    end
    assert_nil process.hours_per_month
    get "/portfolio"

    assert_select "[data-by-process] [data-process=?]", process.code, text: /Bolo de encomenda.*horas não calculadas/m
    assert_select "[data-by-process] [data-process=?]", process.code, text: /0 h\/mês/, count: 0
  end

  test "marks the funnel's stage on the board, filters it by area and shows a suggested ICE in pink" do
    get "/portfolio?aba=oportunidades&etapa=priorizada"

    assert_select "[data-board] [data-stage]", count: 7
    assert_select "#etapa-priorizada[data-marked] [data-opportunity=OPP-0092]"
    assert_select "[data-opportunity=OPP-0092] [data-ice=suggested].text-sug-score", text: "ICE 3·4·5 = 60 · sugerido"
    assert_select "[data-opportunity=OPP-0092] a[href='/portfolio/processos/PROC-0091']", text: "PROC-0091"
    assert_select "[data-opportunity=OPP-0091] [data-ice=none]", text: "sem ICE"

    get "/portfolio?aba=oportunidades&area=atendimento"
    assert_select "[data-board-filter=atendimento]", text: /Atendimento/
    assert_select "[data-board] [data-opportunity]", count: 1
    assert_select "[data-board] [data-opportunity=OPP-0091]"
  end

  test "shows a confirmed ICE without the suggestion's pink" do
    acting_as(:owner) { opportunities_opportunities(:levain_automatico).confirm_ice }
    get "/portfolio?aba=oportunidades"

    assert_select "[data-opportunity=OPP-0092] [data-ice=confirmed]", text: "ICE 3·4·5 = 60"
    assert_select ".text-sug-score", count: 0

    get "/portfolio/OPP-0092"
    assert_select "[data-ice-block=confirmed]"
    assert_select "[data-ice-suggested]", count: 0
  end

  test "keeps em-espera and descartada in the row below the board, with their reason" do
    acting_as(:owner) { opportunities_opportunities(:encomendas).change_status("em-espera", reason: "depois do Natal") }
    get "/portfolio?aba=oportunidades&etapa=em-espera"

    assert_select "#fora-do-fluxo[data-marked] [data-opportunity=OPP-0091]" do
      assert_select "[data-reason]", text: "motivo: depois do Natal"
      assert_select "[data-stage-badge=em-espera]", text: "Em espera"
    end
    assert_select "[data-board] [data-opportunity=OPP-0091]", count: 0
  end

  test "places the points on the matrix, pink while suggested, and reads the chosen one against the rubric" do
    get "/portfolio?aba=matriz"

    assert_select "[data-cell='3-5'] a[data-point=OPP-0092].text-sug-score[href=?]", "/portfolio?aba=matriz&sel=OPP-0092"
    assert_select "[data-unscored] a[data-point=OPP-0091][aria-current=true]"
    assert_select "[data-matrix-notes=OPP-0091] [data-ice-block=none]"

    get "/portfolio?aba=matriz&sel=OPP-0092"
    assert_select "[data-matrix-notes=OPP-0092]" do
      assert_select "[data-ice-block=suggested] .text-sug-score", minimum: 3
      assert_select "[data-ice-suggested]", text: /o caderno do forno mostra três perdas no mês/
      assert_select "[data-rubric-axis=impact] li[data-chosen=true]", text: /\A3 · /
      assert_select "[data-rubric-axis=ease] li[data-chosen=true]", text: /\A5 · /
      assert_select "[data-rubric-axis] li", count: 15
      # The page's word; an agent's rubric keeps Brain 2's (ReadToolsOracleTest).
      assert_select "[data-rubric-axis=impact] li[data-level='5']", text: "5 · Muda resultado de objetivo ou várias áreas (>40h/mês)"
    end
  end

  test "maps each area to its processes and opportunities" do
    get "/portfolio?aba=mapa"

    assert_select "[data-map-area=producao] [data-map-process=PROC-0091] [data-map-opportunity=OPP-0092]"
    assert_select "[data-map-area=atendimento] [data-map-loose] [data-map-opportunity=OPP-0091]"
    assert_select "[data-map-area=financeiro] [data-map-process=PROC-0092]", text: /sem oportunidade/
  end

  test "maps an opportunity once, under its process of another area, and each area says where its own are" do
    acting_as(:owner) { opportunities_opportunities(:encomendas).revise(process: "PROC-0091") }
    get "/portfolio?aba=mapa"

    assert_equal %w[ OPP-0091 OPP-0092 ], css_select("[data-map-opportunity]").map { it["data-map-opportunity"] }.sort
    assert_select "[data-map-area=producao] [data-map-process=PROC-0091] [data-map-opportunity=OPP-0091]", text: /da área Atendimento/
    assert_select "[data-map-process=PROC-0091] [data-map-opportunity=OPP-0092]", text: /da área/, count: 0
    assert_select "[data-map-loose]", count: 0
    assert_select "[data-map-area=atendimento]", text: /1 oportunidade desta área está em um processo de outra área/
    assert_select "[data-map-area=atendimento]", text: /Nada nesta área/, count: 0
  end

  test "lists the areas with their numbers and links to their one editor, Perfil › Áreas" do
    get "/portfolio?aba=areas"

    assert_select "a[data-areas-editor][href=?]", "/configuracoes/perfil?aba=areas", text: "Editar em Perfil › Áreas"
    assert_select "[data-area-card]", count: 3
    assert_select "[data-area-card=producao]" do
      assert_select "h2", text: "Produção"
      assert_select "a[data-area-count=processes][href='/portfolio/processos'] .stat-value", text: "1"
      assert_select "a[data-area-count=opportunities][href=?] .stat-value", "/portfolio?aba=oportunidades&area=producao", text: "1"
      assert_select "[data-area-opportunities] a[href='/portfolio/OPP-0092']"
    end

    follow = css_select("a[data-areas-editor]").first["href"]
    get follow
    assert_response :success
    assert_select "[data-profile-tab=areas] [data-area=producao]"
  end

  test "shows an opportunity's page with its fields, process, ICE, promotion, origin and history" do
    get "/portfolio/OPP-0092"

    assert_select "[data-opportunity-page=OPP-0092] h2", text: "OPP-0092 · Lembrete automático do levain"
    assert_select "nav.breadcrumbs a[href='/portfolio']"
    assert_select "[data-process-field] a[href='/portfolio/processos/PROC-0091']"
    assert_select "[data-evidence] a[href='/documentos/SRC-0001']"
    assert_select "[data-origin] a[href='/documentos/SRC-0001']"
    assert_select "[data-promotion]", text: /Ainda não foi promovida/
    assert_select "[data-ice-block=suggested]"

    get "/portfolio/OPP-0091"
    assert_select "[data-people] a[href='/pessoas/marina-demo']", text: people(:marina_demo).name
    assert_select "[data-history]", text: /Nada registrado ainda/
  end

  # Brain2::History keeps every Brain 2 event as `v2_<type>` on the record it is about; the pages read them in the
  # owner's words, the stage's reason included, and never show the event's or a field's internal name (B-11).
  test "reads the events imported from Brain 2 on both record pages and the board's row, in PT-BR" do
    import_v2 [
      v2(1, "opportunity.added", "OPP-0093", "title" => "Pão de fermentação natural por assinatura", "area" => "atendimento", "status" => "ideia"),
      v2(2, "opportunity.updated", "OPP-0093", "problem" => "clientes pedem toda semana", "people_add" => [ "marina-demo" ]),
      v2(3, "opportunity.scored", "OPP-0093", "impact" => 4, "confidence" => 3, "ease" => 2),
      v2(4, "opportunity.evidence", "OPP-0093", "source" => "SRC-0001"),
      v2(5, "opportunity.status", "OPP-0093", "status" => "em-espera", "reason" => "esperar a reforma acabar"),
      v2(6, "opportunity.archived", "OPP-0093", "note" => "um tipo que esta versão não conhece"),
      v2(7, "process.added", "PROC-0093", "title" => "Assar a fornada da tarde", "area" => "producao", "owner" => "heitor-demo",
        "recurrence" => "semanal", "per_month" => 4, "duration_min" => 60),
      v2(8, "process.updated", "PROC-0093", "duration_min" => 90, "note" => "o forno novo esquenta mais rápido", "pains_add" => [ "fila" ]),
      v2(9, "process.retired", "PROC-0093", "reason" => "o forno novo faz sozinho")
    ]

    get "/portfolio/OPP-0093"
    assert_select "[data-reason]", text: "motivo: esperar a reforma acabar"
    history = css_select("[data-history] [data-history-entry]").map { it.text.squish }
    assert_equal [ "importação registrou uma mudança · um tipo que esta versão não conhece", "importação mudou o estágio · Em espera · esperar a reforma acabar",
      "importação reforçou com uma fonte · SRC-0001",
      "importação deu o ICE · 4 · 3 · 2", "importação mudou · Problema, Pessoas", "importação registrou · Ideia" ].map { "20/11/2026 #{it} [declarado]" }, history
    assert_no_internal_names css_select("[data-history]").text

    get "/portfolio?aba=oportunidades"
    assert_select "#fora-do-fluxo [data-opportunity=OPP-0093] [data-reason]", text: "motivo: esperar a reforma acabar"
    assert_no_internal_names css_select("#fora-do-fluxo").text

    get "/portfolio/processos/PROC-0093"
    history = css_select("[data-history] [data-history-entry]").map { it.text.squish }
    assert_equal [ "importação aposentou · o forno novo faz sozinho", "importação mudou · Duração, Notas, Dores", "importação registrou" ]
      .map { "20/11/2026 #{it} [declarado]" }, history
    assert_no_internal_names css_select("[data-history]").text
  end

  test "shows a process's page with its people by name and how its hours are computed" do
    get "/portfolio/processos/PROC-0091"

    assert_select "[data-process-page=PROC-0091] h2", text: "PROC-0091 · Alimentar o levain"
    assert_select "[data-executors] a[href='/pessoas/marina-demo']", text: people(:marina_demo).name
    assert_select "[data-hours]", text: /21 h\/mês.*21 vezes por mês × 30 min × 2 executores = 21 h\/mês/m

    get "/portfolio/processos?proc=PROC-0092"
    assert_select "[data-process-bar=PROC-0091]"
    assert_select "[data-process-bar=PROC-0092][aria-current=true]"
    assert_select "[data-process-detail=PROC-0092]"
    assert_select "[data-processes-total]", text: "Total: 27 h por mês em 2 processos."
  end

  test "lists on a goal's Do Portfólio tab the opportunities aiming at it" do
    acting_as(:owner) { opportunities_opportunities(:levain_automatico).revise(goal: "GOAL-91") }
    get "/planejamento/GOAL-91?aba=portfolio"

    assert_select "[data-goal-tabs] a[aria-current=page]", text: "Do Portfólio"
    assert_select "[data-goal-opportunities=GOAL-91] [data-opportunity=OPP-0092] [data-ice=suggested]"
  end

  test "escapes the records' text everywhere it shows" do
    acting_as(:owner) do
      opportunities_opportunities(:encomendas).rename("<script>alert(1)</script>")
      opportunities_opportunities(:encomendas).revise(problem: "<img src=x onerror=alert(1)>")
    end

    [ "/portfolio?aba=oportunidades", "/portfolio?aba=matriz&sel=OPP-0091", "/portfolio?aba=mapa", "/portfolio/OPP-0091" ].each do |path|
      get path
      assert_no_match "<script>alert(1)</script>", response.body, path
      assert_no_match "<img src=x", response.body, path
    end
    assert_match "&lt;script&gt;alert(1)&lt;/script&gt;", response.body
  end

  test "reads a tab, a filter or a choice it does not know as none" do
    [ "/portfolio?aba[]=matriz", "/portfolio?aba=oportunidades&etapa[]=x&area[]=producao", "/portfolio?aba=matriz&sel[]=OPP-0092",
      "/portfolio?aba=oportunidades&etapa=<b>&area=../../x", "/portfolio/processos?proc[]=PROC-0092" ].each do |path|
      get path

      assert_response :success, path
      assert_select "[data-board-filter], [data-board] [data-marked]", count: 0
    end
  end

  test "answers 404 for a code or a word it does not hold" do
    [ "/portfolio/OPP-0404", "/portfolio/matriz", "/portfolio/processos/PROC-0404", "/portfolio/processos/OPP-0091", "/portfolio/PROC-0091" ].each do |path|
      get path
      assert_response :not_found, path
    end
  end

  test "leaves Processos out while processes is off, and Portfólio with its pages while opportunities is off" do
    acting_as(:owner) { extensions(:processes).turn_off }
    get "/portfolio?aba=oportunidades"
    assert_select "[data-portfolio-tabs] a", count: 5
    assert_select "a[href^='/portfolio/processos']", count: 0
    get "/portfolio/processos"
    assert_response :not_found

    acting_as(:owner) do
      extensions(:processes).turn_on
      extensions(:opportunities).turn_off
    end
    get "/portfolio"
    assert_response :not_found
    get "/portfolio/processos"
    assert_response :success
    assert_select "[data-portfolio-tabs] a", count: 1
    assert_select "nav[aria-label='Áreas'] a[href='/portfolio']", count: 0
    get "/portfolio/processos/PROC-0091"
    assert_select "nav.breadcrumbs", text: /Portfólio/
    assert_select "a[href='/portfolio']", count: 0
  end

  test "refuses an agent's token on every Portfólio page before any query" do
    token = "agente-#{SecureRandom.hex(8)}"
    reset!

    Brain::BearerAuth.with_tokens(token => { scopes: %w[ read write ] }) do
      [ "/portfolio", "/portfolio/OPP-0092", "/portfolio/processos", "/portfolio/processos/PROC-0091" ].each do |path|
        queries = queries_in { get path, headers: { "Authorization" => "Bearer #{token}", "Accept" => "application/json" } }

        assert_response :forbidden, path
        assert_equal 0, queries, "#{path} queried before refusing"
      end
    end
  end

  test "reads each page in the same number of queries however many opportunities, processes and goals there are" do
    acting_as(:owner) do
      opportunities_opportunities(:levain_automatico).revise(goal: "GOAL-91")
      opportunities_opportunities(:encomendas).change_status("em-espera", reason: "depois do Natal")
    end
    before = page_queries

    acting_as(:owner) do
      %w[ GOAL-91 GOAL-92 GOAL-93 ].each_with_index do |goal, index|
        process = Processes::Process.add(title: "Rotina #{index}", area: "producao", owner: "marina-demo", recurrence: "semanal", duration: "1h")
        Opportunities::Opportunity.add(title: "Ideia #{index}", area: "producao", goal:, process: process.code, people: [ "heitor-demo" ])
          .change_status("em-espera", reason: "depois")
      end
    end

    assert_equal before, page_queries
  end

  private
    # Brain 2's ledger lines, as the import hands them over: the extensions' import entries fold them into their records,
    # and Brain2::History keeps each one as history on the record it is about.
    def import_v2(lines)
      records = lines.map { Brain::Extensions::ImportRecord.from(it) }
      Current.set(presence: "owner", actor_kind: "import", actor_name: "brain2_import") do
        Opportunities::Importer.call(records.select { it.type.start_with?("opportunity.") })
        Processes::Importer.call(records.select { it.type.start_with?("process.") })
        Brain2::History.new(records).write
      end
    end

    def v2(seq, type, id, data)
      { seq:, ts: "2026-11-20T10:00:00-03:00", type:, id:, date: "2026-11-20", by: "owner", prov: "declarado", source: "painel", data: }
    end

    # No event type (v2_opportunity_status) and no field's key (people_add) on screen.
    def assert_no_internal_names(text)
      assert_no_match(/v2_|\b[a-z]+_[a-z_]+\b/, text)
    end

    def page_queries
      [ *TABS, "/portfolio/OPP-0092", "/portfolio/processos/PROC-0091" ].index_with { |path| queries_in { get path } }
    end
end
