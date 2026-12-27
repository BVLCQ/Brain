require "test_helper"
require_relative "../support/brain2_folder"
require_relative "../support/empty_brain"

# Everything somebody wrote in Brain 2 is on a page he opens, or named in the report (P9-01, spec/09 §3). Each text of the ledger below
# is one word said nowhere else, looked for on the page of its record: an event he cannot read is no history of his.
class ImportWordsTest < ActionDispatch::IntegrationTest
  include Brain2Folder, EmptyBrain, DiskFixtures

  # The page of each record, and the words it must show.
  READ = {
    "/tarefas/TASK-0001" => %w[ zttitulo ztlink ztorigem ztsemprazo ztnotaum ztnotadois ztcomoum ztresultadoum ztreabriuum ztdescartou ztreabriudois ztcomodois ztresultadodois ],
    "/tarefas/TASK-0002" => %w[ ztmotivoprazo ], "/tarefas/TASK-0003" => %w[ ztdescartada ],
    "/decisoes/DEC-0001" => %w[ zdtitulo zdcontexto zdracional zdmotivo ],
    "/pessoas/heitor-demo" => %w[ zpnome zppapel zprelacao zpemail zpapelido zpantigo ],
    "/conquistas/WIN-0001" => %w[ zwtitulo zwresultado zwevidencia zwimpacto ],
    "/planejamento/GOAL-1" => %w[ zmudanca zmotivo zevidencia zaprovacao ],
    "/planejamento/GOAL-1/progresso/declarar" => %w[ zavancometa ], "/planejamento/PROJ-1/progresso/declarar" => %w[ zavancoprojeto ],
    "/revisao/PROP-0001" => %w[ zrresumoum zrevidencia ], "/revisao/PROP-0002" => %w[ zrresumodois zrrecusa ], "/revisao/PROP-0003" => %w[ zrresumotres zrissue zrcorpo ],
    "/revisao/PROP-0004" => %w[ zraceite ], "/revisao/PROP-0005" => %w[ zrsuperada ],
    "/revisao/ASK-0001" => %w[ zqtextoum zqopcao ], "/revisao/ASK-0002" => %w[ zqtextodois zqresposta zqcomo ], "/revisao/ASK-0003" => %w[ zqtextotres zqdescarte ],
    "/configuracoes/perfil/areas/producao/editar" => %w[ zanome zanota zaapelido ],
    "/portfolio/processos/PROC-0001" => %w[ zctitulo zcnotaum zcnotadois zcentrada zcferramenta zcdor zcaposentou zltitulo ],
    "/portfolio/OPP-0001" => %w[ zotitulo zoproblema zosugestao zoganho zonotaum zonotadois zoespera zovoltou zonotas zofonte ],
    "/documentos/SRC-0001" => %w[ zdoctitulo zdocresumo ]
  }.freeze

  test "every word of the ledger is read on the page of its record, or its record is named in the report" do
    empty_the_brain
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    folders = Pathname(Dir.mktmpdir("brain2-folder-"))
    folder = write_brain2(folders.join("padaria"), ledger) { it.join("vault/RAW/2026/11/meetings").tap(&:mkpath).join("ata.md").write("# Ata") }
    result = nil
    acting_as(:owner) { Brain2Import::Arrival.bring(folder.to_s, fingerprint: Brain2Import::Arrival.look(folder.to_s)["fingerprint"]) { result = it } }
    get dev_session_path

    READ.each do |path, words|
      get path
      follow_redirect! while response.redirect?
      assert_response :success, path
      assert_empty words.reject { text_of(response.body).include?(it) }, "#{path} does not show them"
    end
    named = result.dig(:core, "adjusted").select { it["rule"] == "person_merged" }.map { it["record"] }
    assert_equal [ "velho-demo → heitor-demo" ], named, "zpporque and zppapelantigo are in the history alone"
    said = ledger.drop(1).flat_map { |line| line["data"].values.flatten.grep(String).flat_map { it.scan(/\bz[a-z]{4,}/) } }.uniq
    assert_empty said - READ.values.flatten - %w[ zpporque zppapelantigo ], "say above where each is read"
  ensure
    FileUtils.rm_rf(folders) if folders
  end

  private
    def text_of(html)
      page = Nokogiri::HTML(html)
      [ page.text, *page.css("input, textarea").map { it["value"] } ].join(" ")
    end

    def ledger
      seq = 1
      says = ->(type, id, by: "owner", **data) { event(seq += 1, type, id:, by:, data: data.transform_keys(&:to_s)) }

      [ owner_added, *people(says), *tasks(says), *plan(says), *review(says), *portfolio(says),
        says["artifact.added", "PROCESSED/2026/11/ata.md", kind: "reuniao", title: "zdoctitulo", summary: "zdocresumo", raw: "RAW/2026/11/meetings/ata.md"] ]
    end

    def people(says)
      [ says["person.added", "heitor-demo", name: "Heitor zpnome", role: "zppapel", relation: "zprelacao", email: "zpemail@demo.test", aliases: [ "zpapelido" ]],
        says["person.added", "velho-demo", name: "Heitor zpantigo", role: "zppapelantigo"], says["person.merged", "velho-demo", into: "heitor-demo", reason: "zpporque"] ]
    end

    def tasks(says)
      [ says["action.opened", "TASK-0001", title: "Assar zttitulo", owner: "voce", due_none_reason: "ztsemprazo", link: "ztlink", origin: "ztorigem"],
        says["action.updated", "TASK-0001", note: "ztnotaum"], says["action.updated", "TASK-0001", by: "agent", note: "ztnotadois", priority: "alta"],
        says["action.closed", "TASK-0001", how: "ztcomoum", outcome: "ztresultadoum"], says["action.reopened", "TASK-0001", reason: "ztreabriuum"],
        says["action.dropped", "TASK-0001", reason: "ztdescartou"], says["action.reopened", "TASK-0001", reason: "ztreabriudois"],
        says["action.closed", "TASK-0001", how: "ztcomodois", outcome: "ztresultadodois"],
        says["action.opened", "TASK-0002", by: "agent", title: "Medir", owner: "voce", due: "2026-12-20", due_suggested: true, due_reason: "ztmotivoprazo"],
        says["action.opened", "TASK-0003", title: "Limpar", owner: "voce"], says["action.dropped", "TASK-0003", reason: "ztdescartada"] ]
    end

    def plan(says)
      [ says["decision.made", "DEC-0001", title: "Forno zdtitulo", decided_by: [ "voce" ], context: "zdcontexto", rationale: "zdracional"], says["decision.superseded", "DEC-0001", reason: "zdmotivo"],
        says["delivery.recorded", "WIN-0001", title: "Planta zwtitulo", ref: "PROJ-1", result: "zwresultado", evidence: "zwevidencia", impact: "zwimpacto"],
        says["progress.declared", "PROJ-1", pct: 40, note: "zavancoprojeto"], says["progress.declared", "GOAL-1", pct: 40, note: "zavancometa"],
        says["plan.changed", nil, by: "agent", diff: "PROJ-1 zmudanca", reason: "zmotivo", evidence: "zevidencia", approval: "zaprovacao"] ]
    end

    def review(says)
      proposed = ->(id, **data) { says["proposal.opened", id, by: "agent", **data] }

      [ proposed["PROP-0001", kind: "outro", summary: "zrresumoum", evidence: "zrevidencia"], proposed["PROP-0002", kind: "outro", summary: "zrresumodois"], says["proposal.rejected", "PROP-0002", quote: "zrrecusa"],
        proposed["PROP-0003", kind: "framework", summary: "zrresumotres", issue_title: "zrissue", issue_body: "zrcorpo"],
        proposed["PROP-0004", kind: "outro", summary: "quatro"], says["proposal.accepted", "PROP-0004", quote: "zraceite"],
        proposed["PROP-0005", kind: "outro", summary: "cinco"], says["proposal.superseded", "PROP-0005", reason: "zrsuperada"],
        says["question.asked", "ASK-0001", by: "agent", text: "zqtextoum?", options: [ "zqopcao" ]],
        says["question.asked", "ASK-0002", by: "agent", text: "zqtextodois?"], says["question.answered", "ASK-0002", answer: "zqresposta"], says["question.applied", "ASK-0002", how: "zqcomo"],
        says["question.asked", "ASK-0003", by: "agent", text: "zqtextotres?"], says["question.dropped", "ASK-0003", reason: "zqdescarte"] ]
    end

    def portfolio(says)
      [ says["area.added", "producao", name: "Produção zanome", note: "zanota", aliases: [ "zaapelido" ]],
        says["process.added", "PROC-0001", title: "Fornada zctitulo", area: "producao", note: "zcnotaum", io: "zcentrada", recurrence: "mensal", tools: [ "zcferramenta" ], pains: [ "zcdor" ]],
        says["process.updated", "PROC-0001", note: "zcnotadois"], says["process.retired", "PROC-0001", reason: "zcaposentou"],
        says["doc.linked", "PROC-0001", target: "PROC-0001", kind: "playbook", ref: "https://exemplo.test/playbook", title: "zltitulo"],
        says["opportunity.added", "OPP-0001", title: "Medir zotitulo", area: "producao", problem: "zoproblema", suggestion: "zosugestao", gain: "zoganho", note: "zonotaum"],
        says["opportunity.updated", "OPP-0001", note: "zonotadois"], says["opportunity.status", "OPP-0001", status: "em-espera", reason: "zoespera"], says["opportunity.status", "OPP-0001", status: "triagem", reason: "zovoltou"],
        says["opportunity.scored", "OPP-0001", impact: 3, confidence: 3, ease: 3, reason: "zonotas"], says["opportunity.evidence", "OPP-0001", source: "zofonte"] ]
    end
end
