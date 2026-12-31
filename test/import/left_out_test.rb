require "test_helper"
require_relative "import_test_helper"

# Nothing of his Brain 2 is left out unsaid (P9-01, spec/09 §3): he puts that folder away on the strength of the report, so what does
# not come is counted before his yes and named after it, and a part that does not read stops the import before he is asked.
class Brain2Import::LeftOutTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  test "names a project outside a goal and a deliverable outside a project, and counts them as not here" do
    goals = GOALS + <<~MARKDOWN

      ## Ideias soltas

      ### PROJ-7 — Loja online
      - [ ] PROJ-7.1 Escolher a plataforma · prazo: 2027-01-10
    MARKDOWN
    folder = instance([ owner_added ], goals:)

    assert_equal({ "project_outside_goal" => 1, "deliverable_without_project" => 1 }, counted(folder, "set_aside").slice("project_outside_goal", "deliverable_without_project"))
    assert_equal [ "PROJ-7 — Loja online" ], look(folder)["set_aside"]["project_outside_goal"]["names"]
    result = bring(folder)
    assert_equal [ [ "PROJ-7 — Loja online" ], [ "PROJ-7.1 — Escolher a plataforma" ] ], named(result, "project_outside_goal", "deliverable_without_project")
    assert_equal({ "projects" => [ 2, 1 ], "deliverables" => [ 2, 1 ] }, result[:compared]["records"].slice("projects", "deliverables"))
  end

  test "names every line of the plan and of its log that becomes nothing, by its number, and the headings of neither" do
    goals = <<~MARKDOWN
      # PLANNING

      <!-- anotação
      do dono -->
      <!-- removidos: GOAL-8 -->
      ## GOAL-1 — Abrir o segundo ponto
      - status: ativo
      Texto solto sobre o ponto.

      ### PROJ-1 — Reforma
      - [ ] PROJ-1.1 Projeto executivo
        - recado: falar com o empreiteiro
      - [ ] comprar tinta
    MARKDOWN
    folder = instance([ owner_added ], goals:) { it.join("vault/PLANNING/log.md").write("# Diário\n\n2026-11-02 · + PROJ-1 entrou\n  porque a obra começou\n2026-11-03 · mudou tudo\n") }

    assert_equal 4, counted(folder, "set_aside")["plan_lines"]
    result = bring(folder)
    assert_equal [ [ "goals.md: 3–4", "goals.md: 8", "goals.md: 12–13", "log.md: 4" ], [ "2026-11-03 · mudou tudo" ] ], named(result, "plan_lines", "plan_log_line")
    assert_equal [ 2, 1 ], result[:compared]["records"]["plan_changes"]
  end

  test "names what the plan says of a goal, a project or a deliverable that Brain does not read" do
    goals = <<~MARKDOWN
      ## GOAL-1 — Abrir o segundo ponto
      - horizonte: no verão
      - métrica: 40 fornadas
      ### PROJ-1 — Reforma
      - dono: voce
      - orçamento: aprovado
      - [ ] PROJ-1.1 Projeto executivo · prazo: amanhã · peso: muito · cor: azul · urgente
      - [ ] PROJ-1.2 Alvará · prazo: ? · peso: 2 · estado: em andamento
      - [ ] PROJ-1.3 Forno · estado: quase
      - [ ] PROJ-1.4 Vitrine · feito: 2026-11-02
    MARKDOWN

    assert_equal [ [ "GOAL-1: métrica", "PROJ-1: orçamento", "PROJ-1.1: prazo", "PROJ-1.1: peso", "PROJ-1.1: cor", "PROJ-1.1: urgente", "PROJ-1.3: estado", "PROJ-1.4: feito", "GOAL-1: horizonte" ].sort ],
      named(bring(instance([ owner_added ], goals:)), "plan_fields").map(&:sort)
  end

  test "names all that a repeated goal or project held" do
    goals = GOALS + "\n## GOAL-1 — De novo\n### PROJ-3 — Vitrine\n- [ ] PROJ-3.1 Vidro\n"

    result = bring(instance([ owner_added ], goals:))
    assert_equal [ [ "GOAL-1", "PROJ-3", "PROJ-3.1" ] ], named(result, "plan_duplicate")
    assert_equal [ 2, 1 ], result[:compared]["records"]["goals"]
  end

  test "names what the configuration says that does not come, by its name and never its value" do
    brain_toml = BRAIN_TOML + "cor = \"segredo-demo\"\n[work]\nstart = \"cedo\"\n[focus]\nblock_min = 30\n[[vacations]]\nstart = \"2026-12-20\"\n"
    watch_toml = WATCH_TOML + "[[source]]\nkind = \"slack\"\n[[source]]\nkey = \"forno\"\nkind = \"termometro\"\n[ajustes]\na = \"segredo-demo\"\n"
    folder = instance([ owner_added ], brain_toml:, watch_toml:)

    assert_equal({ "config_left" => 2, "config_doors" => 1, "config_gone" => 1, "work_unread" => 1, "source_incomplete" => 1 }, counted(folder, "set_aside"))
    result = bring(folder)
    assert_equal [ [ "brain.toml: owner.cor", "watch.toml: ajustes" ], [ "brain.toml: focus.block_min" ], [ "brain.toml: vacations" ], [ "brain.toml: work" ], [ "slack" ], [ "forno" ] ],
      named(result, "config_left", "config_doors", "config_gone", "work_unread", "source_incomplete", "source_kind_unknown")
    assert_equal [ 3, 1 ], result[:compared]["records"]["sources"]
    assert_no_match "segredo-demo", result.to_json
  end

  test "names his name in the configuration when the history has another" do
    other = BRAIN_TOML.sub("Você (demo)", "Outro nome (demo)")

    assert_equal [ "brain.toml: owner.name" ], look(instance([ owner_added ], brain_toml: other))["set_aside"]["config_left"]["names"]
    [ instance([ owner_added ]), instance([ owner_added ], brain_toml: "[owner]\nid = \"voce\"\n"), instance([ event(1, "area.added", id: "producao", data: { "name" => "Produção" }) ], brain_toml: other) ].each do |folder|
      assert_empty look(folder)["set_aside"]
    end
  end

  test "names every file of the folder that does not come: the agent's texts, the notes, the profile's others and what nobody knows" do
    folder = instance([ owner_added ]) do |root|
      { "PROCESSED/2026/11/ata.md" => "# Ata", "FRESH/notes/brief.md" => "n", "FRESH/todo.md" => "t", "PROFILE/sobre.md" => "Padeiro", "PROFILE/cv.txt" => "cv",
        "PROFILE/antigos/a.md" => "a", "PLANNING/ideias.md" => "i", "reports/share/plano.html" => "r", "logs/serve.log" => "l", "PROCESSED/_ledger/events.lock" => "",
        "PROCESSED/_ledger/copia.jsonl" => "{}", "solto.md" => "s" }.each { |path, text| root.join("vault", path).tap { it.dirname.mkpath }.write(text) }
      { ".env" => "CHAVE_DEMO=segredo-demo", "hindsight.env" => "x", "brain.toml.example" => "", "mcporter.json" => "{}", ".state.json" => "{}" }.each { |name, text| root.join("config", name).write(text) }
    end
    expected = { "processed" => %w[ PROCESSED/2026/11/ata.md ], "notes" => %w[ FRESH/notes/brief.md ], "profile" => %w[ PROFILE/antigos/a.md PROFILE/cv.txt ],
      "derived" => %w[ FRESH PROCESSED/_ledger/events.lock config/brain.toml.example logs ], "secrets" => %w[ config/.env config/hindsight.env ], "hidden" => %w[ config/.state.json ],
      "other" => %w[ PLANNING/ideias.md PROCESSED/_ledger/copia.jsonl config/mcporter.json reports/share/plano.html solto.md ] }

    assert_equal expected.transform_values(&:size), counted(folder, "left_out")
    result = bring(folder)
    assert_equal expected, result[:skipped_files].group_by { it["reason"] }.transform_values { |files| files.map { it["path"] }.sort }
    assert_no_match "segredo-demo", result.to_json
    assert_equal "Padeiro", Profile.sole.about
  end

  test "follows a folder of the parts that is a link inside, and names one that leads out without looking in" do
    outside = Pathname(@instances).join("fora").tap(&:mkpath)
    outside.join("segredo-demo.md").write("x")
    folder = instance([ owner_added ]) do |root|
      root.join("vault/PROFILE").mkpath
      root.join("vault/PROFILE/sobre.md").write("Padeiro")
      root.join("vault/PROFILE").rename(root.join("perfil"))
      root.join("vault/PROFILE").make_symlink(root.join("perfil"))
      root.join("vault/reports").make_symlink(outside)
    end

    assert_equal({ "symlink" => 1 }, counted(folder, "left_out"))
    result = bring(folder)
    assert_equal [ "Padeiro", [ "reports" ] ], [ Profile.sole.about, result[:skipped_files].map { it["path"] } ]
  end

  test "refuses before his yes a part whose text is broken or that is no file, naming the part and nothing in it" do
    broken = "segredo-demo caf\xE9\n".b
    parts = { "vault/PLANNING/goals.md" => "o plano", "vault/PLANNING/log.md" => "o diário do plano", "vault/PROFILE/sobre.md" => "o perfil", "config/brain.toml" => "a configuração",
      "config/watch.toml" => "a lista de fontes" }
    parts.each do |path, words|
      [ ->(at) { at.binwrite(broken) }, ->(at) { FileUtils.rm_f(at); File.mkfifo(at) }, ->(at) { FileUtils.rm_f(at); at.mkpath } ].each_with_index do |spoil, way|
        next if words == "o perfil" && way.positive?

        folder = instance([ owner_added ]) { |root| root.join(path).tap { it.dirname.mkpath }.then(&spoil) }
        error = assert_raises(Brain::Extensions::Refused, "#{path} #{way}") { look(folder) }
        assert_equal [ :import_part_broken, true, false ], [ error.reason, error.message.include?(words), error.message.include?("segredo-demo") ], "#{path} #{way}"
      end
    end
  end

  test "says in Portuguese which line of the configuration does not read" do
    error = assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added ], brain_toml: "[owner]\nid = \"voce\"\nsegredo-demo = ?\n")) }

    assert_equal [ :import_config_unreadable, "Brain 2: a linha 3 de brain.toml tem algo que o Brain não entende. Nada foi importado." ], [ error.reason, error.message ]
  end

  test "names each record a task, a decision, a document or a proposal cites and Brain 2 does not have" do
    folder = instance([ owner_added,
      event(2, "action.opened", id: "TASK-0001", data: { "title" => "Assar", "owner" => "voce", "project" => "PROJ-99", "blocked_by" => [ "TASK-0077" ], "unblocks" => [ "TASK-0078" ],
        "people" => %w[ sumiu-demo voce ], "not_dup" => [ "TASK-0079" ] }),
      event(3, "action.opened", id: "TASK-0002", data: { "title" => "Limpar", "owner" => "voce", "deliverable" => "PROJ-1.9" }),
      event(4, "action.dropped", id: "TASK-0002", data: { "reason" => "repetida", "duplicate_of" => "TASK-0080" }),
      event(5, "decision.made", id: "DEC-0001", data: { "title" => "Forno a gás", "decided_by" => %w[ sumiu-demo ], "project" => "PROJ-98" }),
      event(6, "artifact.added", id: "PROCESSED/ata.md", data: { "title" => "Ata", "kind" => "reuniao", "raw" => "RAW/ata.md", "people" => %w[ sumiu-demo ], "projects" => %w[ PROJ-97 ], "deliverable" => "PROJ-1.8" }),
      event(7, "proposal.opened", id: "PROP-0001", data: { "kind" => "unificar-acao", "summary" => "Juntar", "target" => "TASK-0001", "into" => "TASK-0081" }) ]) do |root|
      root.join("vault/RAW").mkpath
      root.join("vault/RAW/ata.md").write("# Ata\n")
    end

    assert_equal [ [ "DEC-0001 → PROJ-98", "DEC-0001 → sumiu-demo", "PROCESSED/ata.md → PROJ-1.8", "PROCESSED/ata.md → PROJ-97", "PROCESSED/ata.md → sumiu-demo", "PROP-0001 → TASK-0081",
      "TASK-0001 → PROJ-99", "TASK-0001 → TASK-0077", "TASK-0001 → TASK-0078", "TASK-0001 → TASK-0079", "TASK-0001 → sumiu-demo", "TASK-0002 → PROJ-1.9", "TASK-0002 → TASK-0080" ] ],
      named(bring(folder), "refs_unknown").map(&:sort)
  end

  test "names an event no record came of, for its id or its type" do
    folder = instance([ owner_added, event(2, "artifact.added", id: "PROCESSED/pao-d'agua.md", data: { "title" => "Pão", "raw" => "RAW/x.md" }), event(3, "forno.aceso", id: "FORNO-1"), event(4, "forno.aceso", id: "FORNO-2") ])

    assert_equal [ [ "PROCESSED/pao-d'agua.md" ], [ "forno.aceso" ] ], named(bring(folder), "event_id_unread", "event_type_unknown")
  end

  test "names each kind of event that becomes no record, with its count, before his yes and after" do
    folder = instance([ owner_added, event(2, "message.drafted", id: "MSG-0001", data: { "to" => "marina-demo", "text" => "segredo-demo" }), event(3, "message.sent", id: "MSG-0001"),
      event(4, "message.drafted", id: "MSG-0002"), event(5, "focus.planned", id: "FOCUS-0001"), event(6, "run.completed", data: { "ok" => true }) ])

    assert_equal({ "history_message" => { "count" => 2, "names" => %w[ MSG-0001 MSG-0002 ] }, "history_focus" => { "count" => 1, "names" => %w[ FOCUS-0001 ] },
      "history_run" => { "count" => 1, "names" => [ "evento 6" ] } }, look(folder)["set_aside"])
    assert_equal [ %w[ MSG-0001 MSG-0002 ], %w[ FOCUS-0001 ] ], named(bring(folder), "history_message", "history_focus")
  end

  test "names a field of an event that not even the history keeps" do
    folder = instance([ owner_added, event(2, "action.opened", id: "TASK-0001", data: { "title" => "Assar", "owner" => "voce" }, "cor" => "segredo-demo") ])

    assert_equal({ "count" => 1, "names" => [ "TASK-0001: cor" ] }, look(folder)["set_aside"]["event_fields"])
    result = bring(folder)
    assert_equal [ [ "TASK-0001: cor" ] ], named(result, "event_fields")
    assert_no_match "segredo-demo", result.to_json
  end

  test "tells what the computer hid among his documents from what may be his" do
    folder = instance([ owner_added ]) do |root|
      root.join("vault/RAW/2026/11/.guardados").mkpath
      root.join("vault/RAW/2026/11/.guardados/contrato.pdf").write("x")
      [ "vault/RAW/2026/11/.DS_Store", "vault/RAW/2026/11/._ata.md", "vault/PROFILE/.sobre.md", "config/.state.json" ].each { |path| root.join(path).tap { it.dirname.mkpath }.write("x") }
    end

    assert_equal({ "hidden" => 3, "hidden_his" => 2 }, counted(folder, "left_out"))
    assert_equal %w[ PROFILE/.sobre.md RAW/2026/11/.guardados ], look(folder)["left_out"]["hidden_his"]["names"]
  end

  test "refuses before his yes an event that makes a record and does not say which" do
    [ event(2, "action.opened", data: { "title" => "segredo-demo", "owner" => "voce" }), event(2, "process.added", id: " ", data: { "title" => "segredo-demo" }) ].each do |line|
      error = assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added, line ])) }
      assert_equal [ :import_event_unnamed, true, false ], [ error.reason, error.message.include?("evento 2 (#{line["type"]})"), error.message.include?("segredo-demo") ]
    end
    { {} => "evento ? (sem tipo)", { "seq" => 2, "id" => "x" } => "evento 2 (sem tipo)" }.each do |line, words|
      assert_includes assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added, line ])) }.message, words
    end
    assert_equal 3, look(instance([ owner_added, event(2, "plan.changed", data: { "diff" => "+ PROJ-1" }), event(3, "connector.pulled") ]))["events"]
  end

  test "says of a file in the place of a folder which part it is, and blames no disk" do
    { "vault/PLANNING" => "o plano", "config" => "a configuração", "vault/PROFILE" => "o perfil", "vault/PROCESSED" => "o histórico" }.each do |path, words|
      folder = instance([ owner_added ]) { |root| root.join(path).then { |at| FileUtils.rm_rf(at); at.write("x") } }

      error = assert_raises(Brain::Extensions::Refused, path) { look(folder) }
      assert_equal [ :import_part_broken, true ], [ error.reason, error.message.include?(words) ], path
    end
  end

  test "names a task that cites itself, a decision that replaces none, and an address or a kind of document that does not come" do
    folder = instance([ owner_added, event(2, "action.opened", id: "TASK-0001", data: { "title" => "Assar", "owner" => "voce", "blocked_by" => [ "TASK-0001" ] }),
      event(3, "decision.made", id: "DEC-0002", data: { "title" => "Forno a gás", "decided_by" => %w[ voce ], "supersedes" => "DEC-0009" }),
      event(4, "artifact.added", id: "PROCESSED/ata.md", data: { "title" => "Ata", "kind" => "reuniao", "raw" => "RAW/ata.md", "link" => "https://example.com/ata" }) ]) do |root|
      root.join("vault/RAW/2026/11/receitas").mkpath
      root.join("vault/RAW/ata.md").write("# Ata\n")
      root.join("vault/RAW/2026/11/receitas/pao.md").write("# Pão\n")
    end

    assert_equal [ [ "TASK-0001" ], [ "DEC-0002 → DEC-0009" ], [ "PROCESSED/ata.md" ], [ "RAW/ata.md" ], [ "RAW/2026/11/receitas/pao.md" ] ],
      named(bring(folder), "refs_itself", "refs_unknown", "artifact_link", "original_day", "original_kind")
  end

  test "tells a folder whose file was written over in place from the one he saw" do
    folder = instance([ owner_added ]) { |root| root.join("vault/RAW").mkpath; root.join("vault/RAW/ata.md").write("# Ata\n") }
    file = folder.join("vault/RAW/ata.md")
    seen, before = look(folder)["fingerprint"], file.stat
    file.open("r+") { it.write("# ATA\n") }
    File.utime(before.atime, before.mtime + 1, file)

    assert_equal [ before.ino, before.size ], [ file.stat.ino, file.stat.size ]
    assert_not_equal seen, look(folder)["fingerprint"]
  end

  test "refuses before his yes an event written as Brain 2 writes none, by its record and what of it is not" do
    [ [ event(2, "process.added", id: "PROC-0001", data: "segredo-demo"), "PROC-0001", "dados" ], [ event(2, "opportunity.scored", id: "OPP-0001", data: [ 1 ]), "OPP-0001", "dados" ],
      [ event(2, "doc.linked", id: "PROC-0001", data: { "target" => 7, "ref" => "https://example.com" }), "PROC-0001", "registro ligado" ],
      [ event(2, "doc.linked", id: "PROC-0001", data: { "target" => "PROC-0001", "ref" => { "a" => 1 } }), "PROC-0001", "endereço do documento" ],
      [ event(2, "message.drafted", id: "MSG-#{"9" * 30}", data: {}), "MSG-#{"9" * 30}", "código" ] ].each do |line, record, field|
      error = assert_raises(Brain::Extensions::Refused, record) { look(instance([ owner_added, line ])) }
      assert_equal [ :import_value_unknown, true, false ], [ error.reason, error.message.include?("“#{record}”, o campo “#{field}”"), error.message.include?("segredo-demo") ]
    end
    assert_equal :import_event_unnamed, assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added, { "seq" => 2, "type" => [ 1 ] } ])) }.reason
    assert_equal :import_value_unknown, assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added ], goals: "## GOAL-#{"9" * 30} — Forno\n")) }.reason
  end

  test "reads ten digits in what numbers nothing: a person, a run of the past and a note among the removed codes" do
    folder = instance([ owner_added, event(2, "person.added", id: "p5511999998888", data: { "name" => "Sonia-demo" }), event(3, "run.completed", id: "R-20261110093000", data: {}) ],
      goals: "#{GOALS}\n<!-- removidos: PROJ-9 · 20261110093000 -->\n")

    assert_equal 3, look(folder)["events"]
    bring(folder)
    assert Person.exists?(slug: "p5511999998888")
    assert_equal [ nil, nil ], Event.where(action: %w[ v2_person_added v2_run_completed ]).where.not("particulars LIKE '%voce%'").pluck(:code)
    assert_empty IdSequence.where("last_number > 1000")
    assert_equal :import_value_unknown, assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added ], goals: "#{GOALS}\n<!-- removidos: P#{"9" * 12} -->\n")) }.reason
  end
end
