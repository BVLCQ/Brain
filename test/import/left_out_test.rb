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
    MARKDOWN

    assert_equal [ [ "GOAL-1: métrica", "PROJ-1: orçamento", "PROJ-1.1: prazo", "PROJ-1.1: peso", "PROJ-1.1: cor", "PROJ-1.1: urgente", "PROJ-1.3: estado", "GOAL-1: horizonte" ].sort ],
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

    assert_equal({ "config_left" => 4, "work_unread" => 1, "source_incomplete" => 1 }, counted(folder, "set_aside"))
    result = bring(folder)
    assert_equal [ [ "brain.toml: focus", "brain.toml: vacations", "brain.toml: owner.cor", "watch.toml: ajustes" ], [ "brain.toml: work" ], [ "slack" ], [ "forno" ] ],
      named(result, "config_left", "work_unread", "source_incomplete", "source_kind_unknown")
    assert_equal [ 3, 1 ], result[:compared]["records"]["sources"]
    assert_no_match "segredo-demo", result.to_json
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

  test "tells a folder whose file was written over in place from the one he saw" do
    folder = instance([ owner_added ]) { |root| root.join("vault/RAW").mkpath; root.join("vault/RAW/ata.md").write("# Ata\n") }
    file = folder.join("vault/RAW/ata.md")
    seen, before = look(folder)["fingerprint"], file.stat
    file.open("r+") { it.write("# ATA\n") }
    File.utime(before.atime, before.mtime + 1, file)

    assert_equal [ before.ino, before.size ], [ file.stat.ino, file.stat.size ]
    assert_not_equal seen, look(folder)["fingerprint"]
  end

  private
    def look(folder) = Brain2Import::Arrival.look(folder.to_s)
    def counted(folder, what) = look(folder)[what].transform_values { it["count"] }

    def bring(folder)
      given = nil
      acting_as(:owner) { Brain2Import::Arrival.bring(folder.to_s, fingerprint: look(folder)["fingerprint"]) { given = it } }
      given
    end

    def named(result, *rules) = rules.map { |rule| result.dig(:core, "adjusted").select { it["rule"] == rule }.map { it["record"] } }
end
