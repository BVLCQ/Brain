require "test_helper"

# Artifacts (spec/02 §4; Brain 2's `artifact`, linked.py and test_deliverable_files.py): the agent's extraction of an
# original, linked to its people and plan nodes, listed on its own deliverable only (L-05).
class ArtifactTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "writes an artifact for an original, with its people, projects and deliverable" do
    original = originals(:manual_forno)
    artifact = acting_as(:agent) do
      Artifact.write(original: "SRC-0905", kind: "documento", title: "Manual do forno a lenha", summary: "Acender com lenha **seca**.",
        people: [ "Heitor-demo" ], projects: [ "PROJ-93" ], deliverable: "PROJ-91.2", prov: "doc")
    end

    assert_equal original, artifact.original
    assert_equal [ "documento", "Manual do forno a lenha", "Acender com lenha **seca**." ], [ artifact.kind, artifact.title, artifact.summary ]
    assert_equal [ people(:heitor_demo) ], artifact.people
    assert_equal [ "PROJ-93", "PROJ-91" ], artifact.project_codes
    assert_equal "PROJ-91.2", artifact.deliverable_code
    assert_equal Date.new(2026, 12, 11), artifact.occurred_on
    assert_equal [ "doc", "SRC-0905" ], [ artifact.prov, artifact.source ]

    event = artifact.events.sole
    assert_equal [ "artifact_written", "doc", "SRC-0905" ], [ event.action, event.prov, event.source ]
    assert_equal({ "original" => "SRC-0905", "kind" => "documento", "title" => "Manual do forno a lenha",
      "summary" => "Acender com lenha **seca**.", "people" => [ "heitor-demo" ], "projects" => [ "PROJ-93", "PROJ-91" ],
      "deliverable" => "PROJ-91.2", "occurred_on" => "2026-12-11" }, event.particulars)
  end

  # cli.cmd_artifact: a legacy code is accepted, and the deliverable's project comes along.
  test "accepts the old forms of plan codes and brings the deliverable's project" do
    artifact = write(deliverable: "P91.1", projects: [ "p91" ])

    assert_equal [ [ "PROJ-91" ], "PROJ-91.1" ], [ artifact.project_codes, artifact.deliverable_code ]
  end

  test "leaves a blank deliverable at the project's level" do
    assert_nil write(deliverable: " ", projects: [ "PROJ-91" ]).deliverable_code
  end

  # Brain 2's schema._plan_node: a plan node an artifact names must exist.
  test "refuses a project or a deliverable the plan does not have" do
    error = assert_raises(Brain::Error::Validation) { write(projects: [ "PROJ-91", "P9" ]) }
    assert_equal "artifact_written: projects: 'PROJ-9' não existe no plano (criar objetivo, projeto ou entregável pede a aprovação do dono)", error.message

    error = assert_raises(Brain::Error::Validation) { write(deliverable: "PROJ-91.9") }
    assert_equal "artifact_written: deliverable: 'PROJ-91.9' não é entregável do plano (PROJ-#.#)", error.message
    assert_nil originals(:manual_forno).artifact
  end

  test "accepts the accented spelling of a meeting" do
    assert_equal "reuniao", write(kind: "reunião").kind
  end

  test "refuses a kind it does not know" do
    error = assert_raises(Brain::Error::Validation) { write(kind: "planilha") }

    assert_equal "artifact_written: kind inválido: 'planilha' — ['conector', 'documento', 'nota', 'reuniao']", error.message
  end

  test "refuses a deliverable or a project that is not one" do
    [ "PROJ-1", "TASK-0901", "entrega" ].each do |value|
      error = assert_raises(Brain::Error::Validation, value) { write(deliverable: value) }
      assert_equal "artifact_written: deliverable: '#{value}' não é entregável (PROJ-#.#)", error.message
    end

    [ "PROJ-1.1", "GOAL-1", "" ].each do |value|
      error = assert_raises(Brain::Error::Validation, value) { write(projects: [ value ]) }
      assert_equal "artifact_written: projects: '#{value}' não é projeto (PROJ-#)", error.message
    end
    assert_nil originals(:manual_forno).artifact
  end

  test "keeps a deliverable within the artifact's projects" do
    artifact = artifacts(:planta)
    artifact.project_codes = [ "PROJ-92" ]

    assert_not artifact.valid?
    assert artifact.errors.added?(:deliverable_code, :outside_projects, project: "PROJ-91")
  end

  # state.raw_index: an original that already has its artifact is skipped (idempotency).
  test "refuses a second artifact for the same original" do
    error = assert_raises(Brain::Error::Validation) { write(original: originals(:planta_reforma)) }

    assert_equal "artifact_written: fonte já processada: SRC-0902 (idempotência — pulado)", error.message
    assert_equal [ artifacts(:planta) ], Artifact.where(original: originals(:planta_reforma)).to_a
  end

  test "refuses an agent's artifact without its provenance, and sources it to its original" do
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:agent) { Artifact.write(original: originals(:manual_forno), kind: "documento", title: "Manual") }
    end
    assert_match "artifact_written: proveniência obrigatória", error.message

    assert_equal "SRC-0905", write.events.sole.source
  end

  test "writes under every presence" do
    PRESENCE_CASES.each_key do |who|
      original = acting_as(:owner) { Original.capture(io: StringIO.new("Nota de #{who}"), filename: "nota-#{who}.md") }
      artifact = acting_as(who) { Artifact.write(original:, kind: "nota", title: "Nota", **provenance_of(who)) }

      assert_equal PRESENCE_CASES[who][:presence], artifact.events.sole.presence, who
    end
  end

  # L-05, test_deliverable_files.py: a deliverable lists only its own artifacts, never its project's whole list.
  test "lists on a deliverable only the artifacts linked to it" do
    assert_equal [ artifacts(:planta) ], Artifact.of_deliverable("PROJ-91.1").to_a
    assert_equal [ artifacts(:planta) ], Artifact.of_deliverable("P91.1").to_a
    assert_empty Artifact.of_deliverable("PROJ-91.2")
    assert_equal [ artifacts(:receitas) ], Artifact.of_deliverable("PROJ-92.1").to_a
    assert_empty Artifact.of_deliverable(nil)
  end

  test "lists on a project every artifact linked to it, its deliverables' included" do
    assert_equal [ artifacts(:planta), artifacts(:obra) ], Artifact.of_project("PROJ-91").order(:title).to_a
    assert_equal [ artifacts(:receitas) ], Artifact.of_project("P92").to_a
    assert_empty Artifact.of_project("PROJ-93")
    assert_empty Artifact.of_project("projeto")
  end

  # L-05: one row per document, Original · Resumo, never the original and its artifact as two rows.
  test "lists one row per document, with its original" do
    write(deliverable: "PROJ-91.1")
    rows = Artifact.of_deliverable("PROJ-91.1").includes(:original).order(:title).to_a

    assert_equal [ "Manual", "Planta da reforma" ], rows.map(&:title)
    assert_equal [ "SRC-0905", "SRC-0902" ], rows.map { it.original.code }
    assert_equal rows.size, rows.map(&:original_id).uniq.size
  end

  test "removes an artifact while its original is in the inbox" do
    artifact = write(people: [ "marina-demo" ])
    acting_as(:owner) { artifact.remove }

    assert_not Artifact.exists?(artifact.id)
    assert_nil originals(:manual_forno).reload.artifact
    removed = Event.where(action: "artifact_removed").sole
    assert_equal({ "original" => "SRC-0905", "kind" => "documento", "title" => "Manual", "people" => [ "marina-demo" ],
      "occurred_on" => "2026-12-11", "prov" => "doc", "source" => "SRC-0905" }, removed.particulars)
  end

  test "refuses to remove the artifact of a processed original" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { artifacts(:planta).remove } }

    assert_equal "artifact_removed: SRC-0902 já foi processado — devolva o original à caixa de entrada antes", error.message
    assert Artifact.exists?(artifacts(:planta).id)
  end

  private
    def write(original: originals(:manual_forno), kind: "documento", title: "Manual", **options)
      acting_as(:agent) { Artifact.write(original:, kind:, title:, prov: "doc", **options) }
    end
end
