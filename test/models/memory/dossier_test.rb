require "test_helper"

module Fermento; end

# The dossier (P5-05, spec/05 §6, Brain 2's dossier.py): the record, the decisions and wins linked to it, and the memory
# bank's excerpts of the documents the records tie to it, each with its code. It works in every mode: with memory off or
# its server down, the records alone, saying so; a reference that names nothing is "não consta".
class Memory::DossierTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper, HttpTimeouts

  Recollection = Brain::Extensions::MemoryProvider::Recollection
  BANK = "brain"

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

  test "names the subject's tag the way the bank tags its memories, never the record's pk (P5-07c)" do
    assert_equal "pessoa:marina-demo", Memory::Dossier.new("marina-demo").tag
    assert_equal "proj:PROJ-91", Memory::Dossier.new("P91").tag
    assert_equal "goal:GOAL-91", Memory::Dossier.new("GOAL-91").tag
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

  test "carries the subject's model page in full mode, once the server has written it" do
    full_mode_with_fake

    acting_as(:owner) { Memory::MentalModels.new.sync }
    assert_equal "unwritten", Memory::Dossier.new("marina-demo").model.state

    acting_as(:owner) { Memory::MentalModels.new.refresh([ "mm-pessoa-marina-demo" ]) }
    model = Memory::Dossier.new("marina-demo").model

    assert_equal "mm-pessoa-marina-demo", model.id
    assert model.written?
    assert_equal Memory::Reflection::LABEL, model.as_json["label"]
    assert_includes model.content, "Marina-demo"
    assert_equal Time.iso8601(FakeHindsight::REFRESHED_AT), model.refreshed_at
    assert_not model.refresh_failed
    assert_match "pista, não fato", model.note
    assert Memory::Dossier.new("marina-demo").as_json.dig("model", "written")
  end

  test "warns beside a written page whose last refresh failed" do
    full_mode_with_fake
    acting_as(:owner) { Memory::MentalModels.new.sync }
    acting_as(:owner) { Memory::MentalModels.new.refresh([ "mm-pessoa-marina-demo" ]) }
    @fake.banks[BANK][:mental_models]["mm-pessoa-marina-demo"]["last_refresh_failed_at"] = "2026-12-14T11:00:00+00:00"

    model = Memory::Dossier.new("marina-demo").model

    assert model.written?
    assert model.refresh_failed
    assert_equal true, Memory::Dossier.new("marina-demo").as_json.dig("model", "refresh_failed")
  end

  test "answers none for a subject the catalog does not name, and never invents a page" do
    full_mode_with_fake
    acting_as(:owner) { Person.add(name: "Dora Recente") }

    model = Memory::Dossier.new("dora-recente").model

    assert_equal "none", model.state
    assert_nil model.content
    assert_match(/Não consta/i, model.note)
  end

  test "says the server is down, and keeps the records" do
    full_mode_with_fake
    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models/mm-pessoa-marina-demo").to_raise(Errno::ECONNREFUSED)

    dossier = nil
    assert_error_reported(Hindsight::Provider::Unreachable) { dossier = Memory::Dossier.new("marina-demo") }

    assert_equal "unavailable", dossier.model.state
    assert_match "não respondeu", dossier.model.note
    assert_equal "Marina-demo", dossier.card["name"], "the records stay"
  end

  test "bounds the model read by the memory's deadline, as the excerpts' recall is" do
    full_mode_with_fake

    timeouts = capturing_http_timeouts { Memory::Dossier.new("marina-demo") }

    assert_equal 2, timeouts.size, "the excerpts' recall and the model read, one call each"
    assert_operator timeouts.first[:read_timeout], :<=, Memory::Dossier::DEADLINE, "the recall rides the deadline"
    assert_operator timeouts.last[:read_timeout], :<=, Memory::Dossier::DEADLINE, "and so does the model read, not the client's default"
  end

  test "carries no model below full mode, without the extension, or for a decision, and asks the server nothing" do
    full_mode_with_fake
    MemorySetup.current.update!(mode: "embed")
    assert_nil Memory::Dossier.new("marina-demo").model
    MemorySetup.current.update!(mode: "none")
    assert_nil Memory::Dossier.new("marina-demo").model
    extensions(:hindsight).update!(enabled: false)
    MemorySetup.current.update!(mode: "full")
    assert_nil Memory::Dossier.new("marina-demo").model

    extensions(:hindsight).update!(enabled: true)
    assert_nil Memory::Dossier.new("DEC-0901").model, "a decision is no catalog subject"

    # the model is asked only where it runs: the excerpts' recall may run, the mental-models endpoint never does
    assert_not_requested :get, %r{/mental-models/}
  end

  test "asks for the model where the dossier's own registry reflects, not where the global one does" do
    full_mode_with_fake
    Brain::Extensions.registry = Brain::Extensions::Registry.new
    install_reflecting_probe

    model = Memory::Dossier.new("marina-demo", registry: @registry).model

    assert_not_nil model, "the gate reads the dossier's registry, not the global one"
    assert_equal "written", model.state
    assert_equal "o que o fermento guarda", model.content
  end

  test "caps a page past the reflection's limit and keeps what the server wrote, odd lines included" do
    full_mode_with_fake
    acting_as(:owner) { Memory::MentalModels.new.sync }
    acting_as(:owner) { Memory::MentalModels.new.refresh([ "mm-pessoa-marina-demo" ]) }
    @fake.banks[BANK][:mental_models]["mm-pessoa-marina-demo"]["content"] = "linha um  linha dois #{"pág" * 3_000} fim"
    model = Memory::Dossier.new("marina-demo").model

    assert_operator model.content.length, :<=, Memory::Reflection::TEXT_MAX
    assert_includes model.content, "  "
    assert_equal Memory::Reflection::TEXT_MAX, Memory::Dossier.new("marina-demo").as_json.dig("model", "content").length
  end

  test "reads the model the same for every presence, and writes nothing" do
    full_mode_with_fake
    acting_as(:owner) { Memory::MentalModels.new.sync }
    acting_as(:owner) { Memory::MentalModels.new.refresh([ "mm-pessoa-marina-demo" ]) }

    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        assert_equal "written", acting_as(who) { Memory::Dossier.new("marina-demo").model.state }, who
      end
    end
  end

  private
    def full_mode_with_fake
      # The hindsight provider, not the fresh registry the setup swapped in for the probe.
      Brain::Extensions.registry = @official
      extensions(:hindsight).update!(enabled: true)
      @fake = FakeHindsight.new
      stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
      MemorySetup.create!(mode: "full", mental_models: true)
    end

    def install_provider(&answer)
      probe = Object.new
      probe.define_singleton_method(:recall) { |_question, bank:, limit:| answer.call }
      Fermento.const_set(:Probe, probe)

      manifest = Brain::Extensions::Manifest.parse("name" => "fermento", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "capabilities" => [ "memory.recall" ])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).memory_provider :fermento, provider: "Fermento::Probe"
      Extension.create!(name: "fermento", version: "1.0.0", enabled: true)
    end

    # A provider whose manifest also says it reflects (the capability the model's gate reads), answering its page
    # without a server, so the gate is what decides, not the wire.
    def install_reflecting_probe
      probe = Object.new
      probe.define_singleton_method(:recall) { |_question, bank:, limit:| [] }
      probe.define_singleton_method(:mental_model) do |id|
        Brain::Extensions::MemoryProvider::MentalModel.new(id: id, name: id, content: "o que o fermento guarda",
          refreshed_at: Time.utc(2026, 12, 14, 11, 0, 0), refresh_failed: false)
      end
      Fermento.const_set(:Probe, probe)

      manifest = Brain::Extensions::Manifest.parse("name" => "fermento", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "capabilities" => [ Brain::Extensions::MemoryProvider::CAPABILITY, Brain::Extensions::MemoryProvider::REFLECT_CAPABILITY ])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).memory_provider :fermento, provider: "Fermento::Probe"
      Extension.create!(name: "fermento", version: "1.0.0", enabled: true)
    end

    def recollection(code, excerpt, score: 0.9)
      Recollection.new(bank: "memory", code:, label: "[observado]", excerpt:, score:)
    end
end
