require "test_helper"
require_relative "import_test_helper"

# What the check report compares (Brain2::Tally, spec/09 §3): every kind of record an import writes. Two walks keep a new importer
# from being left out of it: every type of the ledger is in the instance below, and every table the import wrote is compared or is
# said here to be part of a record that is.
class Brain2::TallyTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  # What is written with a record compared, or by Brain about the import itself. What a part loses is named (`refs_unknown`).
  PARTS = %w[ person_aliases artifact_people task_closures involvements task_blocks duplicate_pairs deciders
    active_storage_blobs active_storage_attachments ].freeze
  OF_BRAIN = %w[ schema_migrations ar_internal_metadata events extensions id_sequences ].freeze

  test "compares every table an import of every type of event writes" do
    result = import(everything).result
    written = ActiveRecord::Base.connection.tables.grep_v(/\Asearch_records/).select { ActiveRecord::Base.connection.select_value("SELECT EXISTS (SELECT 1 FROM #{it})") == 1 }

    assert_empty Brain2Import::Ledger::TYPES.keys - result[:events].keys, "give the instance below one of each"
    assert_empty written - Brain2::Tally.tables - PARTS - OF_BRAIN, "compare it in Brain2::Tally"
    assert_empty Brain2::Tally.tables - written, "the instance below writes one of each kind"
    assert_empty result[:compared]["records"].reject { |_, (read, here)| read == here && read.positive? }
  end

  test "sends every type an extension imports to that extension, and compares it" do
    entries = Brain::Extensions.registry.entries(:import_entry)

    entries.each do |entry|
      assert_equal [ entry.extension ], entry.attributes[:types].map { Brain2Import::Ledger::TYPES[it] }.uniq, entry.extension
      assert_includes Brain2::Tally.kinds, entry.extension
    end
    assert_equal entries.map(&:extension).sort, Brain2Import::Ledger::EXTENSIONS.sort
  end

  test "tells each kind that did not come whole" do
    folder = everything
    { "processes" => Processes::Importer, "opportunities" => Opportunities::Importer }.each do |kind, importer|
      losing(importer, :call) { assert_not_equal(*compared(folder)[kind], kind) }
    end
    { "areas" => Area, "sources" => Source, "progress" => ProgressDeclaration, "plan_changes" => PlanChange, "doc_links" => DocLink, "shifts" => Shift, "profile" => Profile,
      "goals" => Goal, "tasks" => Task, "people" => Person }.each do |kind, model|
      just_after(Brain::Extensions::CoreImport, :finish) { model.lease_connection.execute("PRAGMA defer_foreign_keys = ON"); model.order(:id).last.then { |row| model.where(id: row.id).delete_all } }
      assert_not_equal(*compared(folder)[kind], kind)
    end
  end

  private
    def compared(folder)
      records = nil
      ActiveRecord::Base.transaction do
        records = import(folder).result[:compared]["records"]
        raise ActiveRecord::Rollback
      end
      records
    end

    def losing(object, method)
      real = object.method(method)
      object.define_singleton_method(method) { |*| [] }
      yield
    ensure
      object.define_singleton_method(method, real)
    end

    # One event of every type Brain 2 writes, and one of everything a folder holds.
    def everything
      seq = 0
      told = ->(type, id = nil, **data) { event(seq += 1, type, id:, data: data.transform_keys(&:to_s)) }
      ref = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOp/edit"
      lines = [ told["person.added", "voce", name: "Você (demo)", aliases: [ "Chefe" ]], told["person.added", "marina-demo", name: "Marina (demo)"], told["person.added", "marina-antiga-demo", name: "Marina (antiga)"],
        told["person.updated", "marina-demo", role: "sócia"], told["person.merged", "marina-antiga-demo", into: "marina-demo"],
        told["area.added", "producao", name: "Produção"], told["area.updated", "producao", note: "a cozinha"],
        told["action.opened", "TASK-0001", title: "Pedir orçamento", owner: "voce", people: [ "marina-demo" ], not_dup: [ "TASK-0002" ]],
        told["action.opened", "TASK-0002", title: "Ver a lenha", owner: "voce", blocked_by: [ "TASK-0001" ]], told["action.updated", "TASK-0001", priority: "alta"],
        told["action.closed", "TASK-0001", how: "ok"], told["action.reopened", "TASK-0001"], told["action.dropped", "TASK-0001", reason: "desistiu"],
        told["decision.made", "DEC-0001", title: "Forno a gás", decided_by: [ "voce" ]], told["decision.made", "DEC-0002", title: "Forno a lenha", decided_by: [ "voce" ]],
        told["decision.superseded", "DEC-0001", by: "DEC-0002", reason: "preço"], told["delivery.recorded", "WIN-0001", title: "Forno no lugar", ref: "PROJ-1"], told["deliverable.updated", "PROJ-1.1", state: "feito"],
        told["artifact.added", "PROCESSED/ata.md", title: "Ata", kind: "reuniao", raw: "RAW/ata.md", people: [ "voce" ]],
        told["proposal.opened", "PROP-0001", kind: "outro", summary: "Comprar lenha"], told["proposal.accepted", "PROP-0001", quote: "ok"],
        told["proposal.opened", "PROP-0002", kind: "outro", summary: "Vender lenha"], told["proposal.rejected", "PROP-0002", quote: "não"],
        told["proposal.opened", "PROP-0003", kind: "outro", summary: "Trocar lenha"], told["proposal.superseded", "PROP-0003", reason: "velha"],
        told["progress.declared", "PROJ-1", pct: 40], told["plan.changed", diff: "+ PROJ-1 Reforma", reason: "começou"],
        told["question.asked", "ASK-0001", text: "Abre no domingo?"], told["question.answered", "ASK-0001", answer: "sim"], told["question.applied", "ASK-0001", how: "avisou"],
        told["question.asked", "ASK-0002", text: "Fecha na segunda?"], told["question.dropped", "ASK-0002", reason: "passou"],
        told["process.added", "PROC-0001", title: "Fornada", area: "producao", owner: "voce", recurrence: "diaria"], told["process.updated", "PROC-0001", io: "pão"],
        told["process.added", "PROC-0002", title: "Entrega", area: "producao", owner: "voce", recurrence: "diaria"], told["process.retired", "PROC-0002", reason: "acabou"],
        told["opportunity.added", "OPP-0001", title: "Medir a fornada", area: "producao"], told["opportunity.updated", "OPP-0001", problem: "sobra"],
        told["opportunity.scored", "OPP-0001", impact: 3, confidence: 3, ease: 3], told["opportunity.evidence", "OPP-0001", source: "chat"],
        told["opportunity.status", "OPP-0001", status: "triagem"], told["opportunity.promoted", "OPP-0001", goal: "GOAL-1", project: "PROJ-1"],
        told["doc.linked", "PROC-0001", target: "PROC-0001", kind: "playbook", ref:], told["doc.closed", "PROC-0001", target: "PROC-0001", ref:, action: "done"] ]
      lines += (Brain2Import::Ledger::TYPES.keys - lines.map { it["type"] }).map { |type| told[type, ("PROC-0001" if type.start_with?("doc.")), target: "PROC-0001", ref: "https://example.com/outro"] }

      instance(lines, watch_toml: WATCH_TOML) do |root|
        root.join("vault/RAW").mkpath
        root.join("vault/RAW/ata.md").write("# Ata\n")
      end
    end
end
