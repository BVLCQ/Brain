require "json"
require "pathname"

# Fictional Brain 2 folders, the bakery's (A-07), written where a test says: from ledger lines, or a whole small one. Run as a
# program, it writes the whole one for a live scenario: `ruby test/support/brain2_folder.rb <folder that is not there yet>`, with `--keys` for made-up keys too, and
# `--goals` for a stand-in of Brain 2's program that counts one goal otherwise.
module Brain2Folder
  extend self

  GOALS = <<~MARKDOWN
    # PLANNING

    ## GOAL-1 — Abrir o segundo ponto da Forno & Farinha
    - status: ativo
    - horizonte: 2027-02-15

    ### PROJ-1 — Reforma do novo ponto
    - status: ativo
    - dono: voce
    - [ ] PROJ-1.1 Projeto executivo aprovado · prazo: 2026-12-10 · peso: 2
  MARKDOWN

  BRAIN_TOML = <<~TOML
    [owner]
    id = "voce"
    name = "Você (demo)"
  TOML

  WATCH_TOML = <<~TOML
    [[source]]
    key = "slack-socios"
    kind = "slack"
    window = "2d"
    channel = "#socios-demo"
    note = "canal dos sócios"
  TOML

  # A Brain 2 instance with these ledger lines (hashes are written as JSON, strings as they are), the bakery's owner and
  # plan, and whatever files the block adds.
  def write_brain2(root, lines = [], goals: GOALS, brain_toml: BRAIN_TOML, watch_toml: nil)
    root = Pathname(root)
    %w[ vault/PROCESSED/_ledger vault/PLANNING config ].each { root.join(it).mkpath }
    root.join("vault/PROCESSED/_ledger/events.jsonl").binwrite(lines.map { it.is_a?(String) ? it : it.to_json }.join("\n") + "\n")
    root.join("vault/PLANNING/goals.md").write(goals)
    root.join("config/brain.toml").write(brain_toml)
    root.join("config/watch.toml").write(watch_toml) if watch_toml
    yield root if block_given?
    root
  end

  def event(seq, type, id: nil, data: {}, by: "owner", date: "2026-11-20", source: "chat", **extra)
    { "seq" => seq, "ts" => "2026-11-20T09:00:00-03:00", "type" => type, "id" => id, "date" => date, "by" => by,
      "prov" => (by == "agent" ? "observado" : "declarado"), "source" => source, "data" => data, **extra.transform_keys(&:to_s) }.compact
  end

  def owner_added(seq = 1)
    event(seq, "person.added", id: "voce", data: { "name" => "Você (demo)", "role" => "sócio-padeiro" })
  end

  # One of each kind of thing, and one of each kind that stays out: 9 events, 4 files that come (2 of them the same), a link, a
  # hidden file and the file of the keys.
  def write_bakery(root)
    write_brain2(root, bakery_events, watch_toml: WATCH_TOML) do |folder|
      raw = folder.join("vault/RAW/2026/11/meetings").tap(&:mkpath)
      raw.join("ata-da-fornada.md").write("# Ata da fornada\n")
      raw.join("copia-da-ata.md").write("# Ata da fornada\n")
      raw.join("orcamento-do-forno.md").write("# Orçamento do forno\n")
      raw.join("lista-de-insumos.md").write("# Lista de insumos\n")
      raw.join("atalho.md").make_symlink(folder.join("config/brain.toml"))
      raw.join(".DS_Store").write("x")
      folder.join("vault/PROFILE").mkpath
      folder.join("vault/PROFILE/sobre.md").write("Padeiro e sócio da Forno & Farinha.\n")
      folder.join("config/.env").write("CHAVE_DEMO=segredo-demo\n")
      folder.join("brainlib").mkpath
      folder.join("brainlib/__init__.py").write("__version__ = \"2.63.4\"\n")
    end
  end

  # The same, with made-up keys of each kind and the providers they were for (P9-02).
  def add_keys(folder)
    folder.join("config/brain.toml").open("a") { it.write("[memory]\nllm_provider = \"fireworks\"\nembeddings_provider = \"openai\"\n") }
    names = %w[ HINDSIGHT_API_LLM_API_KEY HINDSIGHT_API_EMBEDDINGS_OPENAI_API_KEY GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET GOOGLE_REFRESH_TOKEN GITHUB_TOKEN CHAVE_DEMO_KEY ]
    folder.join("config/.env").write("#{names.map { "#{it}=segredo-demo" }.join("\n")}\nsk-demo-0001=\n")
    folder
  end

  def bakery_events
    [ owner_added, event(2, "person.added", id: "marina-demo", data: { "name" => "Marina (demo)", "role" => "chef de confeitaria" }),
      event(3, "area.added", id: "producao", data: { "name" => "Produção" }),
      event(4, "action.opened", id: "TASK-0001", data: { "title" => "Pedir orçamento do forno", "owner" => "voce", "due" => "2026-12-20" }),
      event(5, "action.opened", id: "TASK-0002", data: { "title" => "Mandar a lista de insumos", "owner" => "marina-demo", "list" => "waiting" }),
      event(6, "decision.made", id: "DEC-0001", data: { "title" => "Ficar com o forno a gás", "decided_by" => [ "voce" ] }),
      event(7, "artifact.added", id: "PROCESSED/2026/11/ata.md", by: "agent", source: "RAW/2026/11/meetings/ata-da-fornada.md",
        data: { "title" => "Ata da fornada", "kind" => "reuniao", "raw" => "RAW/2026/11/meetings/ata-da-fornada.md" }),
      event(8, "process.added", id: "PROC-0001", data: { "title" => "Recebimento de insumos", "area" => "producao", "owner" => "voce" }),
      event(9, "message.drafted", id: "MSG-0001", data: { "to" => "marina-demo", "text" => "Oi" }) ]
  end

  # Everything about a folder that a program could change by touching it.
  def picture_of(root)
    Pathname(root).glob("**/*", File::FNM_DOTMATCH).sort.to_h do |path|
      stat = path.lstat
      [ path.to_s, [ stat.ftype, stat.mode, stat.size, stat.mtime, stat.ctime, stat.ino, (path.binread if stat.file? && path.readable?) ] ]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  folder = ARGV.first or abort "Say the folder to write"
  abort "#{folder} is there already" if File.exist?(folder)
  written = Brain2Folder.write_bakery(File.expand_path(folder))
  Brain2Folder.add_keys(written) if ARGV.include?("--keys")
  if ARGV.include?("--goals")
    require_relative "brain2_program"
    Brain2Program.write_program(written, goals: { "GOAL-1" => [ 40, "atencao" ] })
  end
  puts written
end
