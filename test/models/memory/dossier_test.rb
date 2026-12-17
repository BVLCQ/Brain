require "test_helper"

module Fermento; end

# The dossier (P5-05, spec/05 §6, Brain 2's dossier.py): the record, the decisions and wins linked to it, and the memory
# bank's excerpts of the documents the records tie to it, each with its code. It works in every mode: with memory off or
# its server down, the records alone, saying so; a reference that names nothing is "não consta".
class Memory::DossierTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper

  Recollection = Brain::Extensions::MemoryProvider::Recollection

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
  end

  teardown do
    Brain::Extensions.registry = @official
    Fermento.send(:remove_const, :Probe) if Fermento.const_defined?(:Probe, false)
  end

  test "builds a person's dossier: the card, the open tasks with the overdue first, the decisions and the wins" do
    dossier = Memory::Dossier.new("voce")

    assert_equal [ "person", "voce" ], [ dossier.kind, dossier.code ]
    assert_equal "sócio-padeiro", dossier.card["role"]
    assert_equal [ "TASK-0908", "atrasada" ], [ dossier.open_tasks.first.code, dossier.open_tasks.first.status ]
    assert_operator dossier.open_tasks.size, :<=, Memory::Dossier::OPEN_TASKS
    assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], dossier.decisions.map(&:code)
    assert_equal %w[ WIN-0901 ], dossier.wins.map(&:code)
    assert_equal [ [], "off" ], [ dossier.excerpts, dossier.memory ]
  end

  test "builds a decision's dossier with what it superseded or what superseded it" do
    dossier = Memory::Dossier.new("D-901")

    assert_equal [ "decision", "DEC-0901" ], [ dossier.kind, dossier.code ]
    assert_equal [ "substituida", "DEC-0902", %w[ voce marina-demo ].sort ], [ dossier.card["status"], dossier.card["superseded_by"], dossier.card["decided_by"].sort ]
    assert_equal %w[ DEC-0902 ], dossier.decisions.map(&:code)
    assert_equal %w[ DEC-0901 ], Memory::Dossier.new("DEC-0902").decisions.map(&:code)
  end

  test "builds a project's and a goal's dossier with their state and progress" do
    project = Memory::Dossier.new("P91")
    assert_equal [ "project", "PROJ-91", "Reforma da loja", "ativo" ], [ project.kind, project.code, project.card["title"], project.card["status"] ]
    assert_equal projects(:reforma).progress.pct, project.card["progress"]
    assert_equal projects(:reforma).goal.code, project.card["goal"]

    goal = Memory::Dossier.new("GOAL-91")
    assert_equal [ "goal", "Primeiro ponto sem sustos" ], [ goal.kind, goal.card["title"] ]
  end

  test "adds the memory bank's excerpts of the documents tied to the record, labelled from them, and no others" do
    install_provider do
      [ recollection("SRC-0901", "na obra, o forno a lenha fica"), recollection("SRC-0902", "a planta da reforma"),
        recollection("SRC-0903", "as receitas de Natal"), recollection("SRC-9999", "um documento que não existe") ]
    end

    marina = Memory::Dossier.new("marina-demo")
    assert_equal [ [ "SRC-0901", "[doc]", Date.new(2026, 12, 10) ], [ "SRC-0903", "[doc]", Date.new(2026, 12, 9) ] ], marina.excerpts.map { [ it.code, it.label, it.on ] }
    assert_equal "answered", marina.memory

    assert_equal %w[ SRC-0901 SRC-0902 ], Memory::Dossier.new("PROJ-91").excerpts.map(&:code)
    assert_equal %w[ SRC-0901 SRC-0902 SRC-0903 ], Memory::Dossier.new("GOAL-91").excerpts.map(&:code), "both of its projects"
  end

  test "drops an excerpt under the router's abstention threshold, linked or not" do
    install_provider do
      [ recollection("SRC-0901", "na obra, o forno a lenha fica", score: Memory::Router::MIN_SCORE - 0.01),
        recollection("SRC-0902", "a planta da reforma", score: Memory::Router::MIN_SCORE) ]
    end

    dossier = Memory::Dossier.new("PROJ-91")
    assert_equal %w[ SRC-0902 ], dossier.excerpts.map(&:code)
    assert_equal "answered", dossier.memory
  end

  test "stands on the records alone when the memory server is down, and says so" do
    install_provider { raise Brain::Extensions::MemoryProvider::Unavailable, "fora do ar" }

    dossier = nil
    assert_error_reported(Brain::Extensions::MemoryProvider::Unavailable) { dossier = Memory::Dossier.new("PROJ-91") }
    assert_equal [ [], "unavailable" ], [ dossier.excerpts, dossier.memory ]
    assert_equal "Reforma da loja", dossier.card["title"]
  end

  test "says não consta for what is no record and no person, and asks which for a name two people share" do
    [ "PROJ-9999", "GOAL-77", "DEC-0999", "ninguém-demo", "" ].each do |reference|
      error = assert_raises(Brain::Error::NotFound, reference) { Memory::Dossier.new(reference) }
      assert_match(/não consta/, error.message)
    end
    assert_raises(Brain::Error::Ambiguous) { Memory::Dossier.new("Chef-demo") }
  end

  test "reads the same for every presence, and writes nothing" do
    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        assert_equal %w[ DEC-0902 DEC-0903 DEC-0901 ], acting_as(who) { Memory::Dossier.new("voce").decisions.map(&:code) }, who
      end
    end
  end

  private
    def install_provider(&answer)
      probe = Object.new
      probe.define_singleton_method(:recall) { |_question, bank:, limit:| answer.call }
      Fermento.const_set(:Probe, probe)

      manifest = Brain::Extensions::Manifest.parse("name" => "fermento", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "capabilities" => [ "memory.recall" ])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).memory_provider :fermento, provider: "Fermento::Probe"
      Extension.create!(name: "fermento", version: "1.0.0", enabled: true)
    end

    def recollection(code, excerpt, score: 0.9)
      Recollection.new(bank: "memory", code:, label: "[observado]", excerpt:, score:)
    end
end
