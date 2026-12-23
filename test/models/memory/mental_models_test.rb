require "test_helper"

# Mental models (P5-07, spec/05 §6): Brain 2's MentalModelsTests (the catalog from the plan and the people, a sync that
# creates and removes orphans and is idempotent, refused outside full mode and without the owner's switch), on the fake
# Hindsight, and the rules Brain 3 adds: the owner's act, the models Brain did not create left alone, the refresh.
class Memory::MentalModelsTest < ActiveSupport::TestCase
  BANK = "brain"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.create!(mode: "full", mental_models: true)
  end

  test "makes the catalog from the active goals and projects and the people with the most links" do
    catalog = Memory::MentalModels.new.catalog.index_by(&:id)

    assert_equal %w[ mm-goal-91 mm-goal-92 mm-proj-91 mm-proj-92 mm-proj-93 ], catalog.keys.grep(/\Amm-(goal|proj)-/).sort
    assert_not_includes catalog.keys, "mm-goal-93", "a frozen goal is not a subject"
    assert_not_includes catalog.keys, "mm-proj-94", "nor a project left for later"
    assert_equal [ "proj:PROJ-91" ], catalog.fetch("mm-proj-91").tags
    assert_equal [ "project", "PROJ-91" ], catalog.fetch("mm-proj-91").to_h.values_at(:kind, :code)
    assert_includes catalog.fetch("mm-goal-91").source_query, "ativo"
    assert_match(/progress|sem progresso/, catalog.fetch("mm-goal-91").source_query, "the record's state, as the model computed it")

    people = catalog.values.select { it.kind == "person" }
    assert_includes people.map(&:id), "mm-pessoa-marina-demo"
    assert_equal [ "pessoa:marina-demo" ], catalog.fetch("mm-pessoa-marina-demo").tags
    assert_not_includes people.map(&:code), people(:voce).slug, "the owner is not a subject of his own memory"
    assert_operator people.size, :<=, Memory::MentalModels::PEOPLE
  end

  test "writes the progress the model computed into the question, never leaving it to the LLM" do
    goal = goals(:sem_sustos)
    entry = Memory::MentalModels.new.catalog.find { it.code == goal.code }
    expected = goal.progress.pct ? "progresso #{goal.progress.pct}%" : "sem progresso calculado"

    assert_includes entry.source_query, expected
  end

  test "asks about a title or a name whole, on one line, or about its code when it cannot be" do
    projects(:reforma).update_column(:title, "Reforma\n da loja, sala < 3")
    people(:marina_demo).update_column(:name, "Marina-demo\u2028chefe")
    catalog = Memory::MentalModels.new.catalog.index_by(&:id)
    assert catalog.fetch("mm-proj-91").source_query.start_with?("Onde estamos com Reforma da loja, sala < 3? "), catalog.fetch("mm-proj-91").source_query
    assert catalog.fetch("mm-pessoa-marina-demo").source_query.start_with?("Onde estamos com Marina-demo chefe? ")

    title = "Reforma <loja>\u{E0041}"
    projects(:reforma).update_column(:title, title)
    people(:marina_demo).update_column(:name, "Marina-demo <system>")
    catalog = Memory::MentalModels.new.catalog.index_by(&:id)
    assert catalog.fetch("mm-proj-91").source_query.start_with?("Onde estamos com PROJ-91? "), catalog.fetch("mm-proj-91").source_query
    assert catalog.fetch("mm-pessoa-marina-demo").source_query.start_with?("Onde estamos com marina-demo? ")
    assert_includes catalog.fetch("mm-proj-91").name, title, "the label stays as it is written"
  end

  test "names each catalog entry by its subject, as the dossier asks the same model (P5-07c)" do
    catalog = Memory::MentalModels.new.catalog.index_by(&:id)

    assert_equal "mm-goal-91", Memory::MentalModels.id_for("goal", goals(:sem_sustos))
    assert_equal "mm-proj-91", Memory::MentalModels.id_for("project", projects(:reforma))
    assert_equal "mm-pessoa-marina-demo", Memory::MentalModels.id_for("person", people(:marina_demo))
    assert_nil Memory::MentalModels.id_for("decision", decisions(:forno_lenha)), "a decision is no catalog subject"

    assert catalog.key?("mm-goal-91"), "the catalog's ids are the ones id_for names"
  end

  test "names each subject's tag once, the catalog's and the screens' alike (P5-07c)" do
    assert_equal "goal:GOAL-91", Memory::MentalModels.tag_for("goal", goals(:sem_sustos))
    assert_equal "proj:PROJ-91", Memory::MentalModels.tag_for("project", projects(:reforma))
    assert_equal "pessoa:marina-demo", Memory::MentalModels.tag_for("person", people(:marina_demo))
    assert_nil Memory::MentalModels.tag_for("decision", decisions(:forno_lenha))

    catalog = Memory::MentalModels.new.catalog.index_by(&:id)
    assert_equal [ Memory::MentalModels.tag_for("project", projects(:reforma)) ], catalog.fetch("mm-proj-91").tags
    assert_equal [ Memory::MentalModels.tag_for("person", people(:marina_demo)) ], catalog.fetch("mm-pessoa-marina-demo").tags
  end

  test "creates the catalog's models, removes the orphans Brain made, and does nothing more the second time" do
    @fake.banks[BANK] = { name: BANK, config: {}, documents: {}, mental_models: {
      "mm-proj-99" => { "id" => "mm-proj-99", "name" => "projeto fechado" },
      "modelo-do-servidor" => { "id" => "modelo-do-servidor", "name" => "de outro programa" }
    } }

    first = owner { Memory::MentalModels.new.sync }

    assert_includes first["created"], "mm-goal-91"
    assert_equal [ "mm-proj-99" ], first["removed"]
    assert_equal first["catalog"], first["created"].size
    assert_includes @fake.banks[BANK][:mental_models].keys, "modelo-do-servidor", "a model Brain did not create is never touched"
    assert_equal [ "proj:PROJ-91" ], @fake.banks.dig(BANK, :mental_models, "mm-proj-91", "tags")
    assert_equal "delta", @fake.banks.dig(BANK, :mental_models, "mm-proj-91", "trigger", "mode")

    second = owner { Memory::MentalModels.new.sync }
    assert_equal [ [], [], first["catalog"] ], [ second["created"], second["removed"], second["kept"].size ]
  end

  test "counts a model another sync created a moment before as kept" do
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models")
      .to_return(status: 409, body: { detail: "already exists" }.to_json)

    result = owner { Memory::MentalModels.new.sync }

    assert_empty result["created"]
    assert_equal result["catalog"], result["kept"].size
  end

  test "is refused outside full mode and without the owner's switch, sending nothing" do
    [ { mode: "embed", mental_models: false }, { mode: "none", mental_models: false }, { mode: "full", mental_models: false } ].each do |setup|
      MemorySetup.current.update!(setup)

      assert_no_difference -> { EgressEntry.count }, setup.inspect do
        error = assert_raises(Brain::Error::Validation, setup.inspect) { owner { Memory::MentalModels.new.sync } }
        assert_match(setup[:mode] == "full" ? /desligados/ : /modo completo/, error.message)
        assert_raises(Brain::Error::Validation, setup.inspect) { owner { Memory::MentalModels.new.refresh } }
      end
    end

    assert_not_requested :any, FakeHindsight::ROOT
  end

  test "lets the owner and his relay sync, sends an agent alone to the gate and refuses an unattended run" do
    assert owner { Memory::MentalModels.new.sync }["created"].any?
    assert acting_as(:relay) { Memory::MentalModels.new.sync }

    assert_no_difference -> { EgressEntry.count } do
      assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Memory::MentalModels.new.sync } }
      assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Memory::MentalModels.new.refresh } }
      assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Memory::MentalModels.new.refresh } }
    end
  end

  test "records each act on the setup that holds the switch, with the ids, and none for a refusal" do
    synced = owner { Memory::MentalModels.new.sync }
    acting_as(:relay) { Memory::MentalModels.new.refresh(%w[ mm-proj-91 ]) }

    sync, refresh = Event.where(eventable: MemorySetup.current).order(:id).last(2)
    assert_equal [ "memory_setup_mental_models_synced", "owner" ], [ sync.action, sync.presence ]
    assert_equal synced["created"], sync.particulars["created"]
    assert_equal [ "memory_setup_mental_models_refreshed", %w[ mm-proj-91 ], "pode registrar" ], [ refresh.action, refresh.particulars["ids"], refresh.quote ]

    assert_no_difference -> { Event.count } do
      assert_raises(Brain::Error::NotFound) { owner { Memory::MentalModels.new.refresh(%w[ mm-proj-404 ]) } }
    end
  end

  test "refreshes every model it holds, or the ones named, and refuses one it does not hold before asking any" do
    owner { Memory::MentalModels.new.sync }

    assert_equal %w[ mm-proj-91 ], owner { Memory::MentalModels.new.refresh(%w[ mm-proj-91 mm-proj-91 ]) }
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models/mm-proj-91/refresh", times: 1

    error = assert_raises(Brain::Error::NotFound) { owner { Memory::MentalModels.new.refresh(%w[ mm-goal-91 mm-proj-404 ]) } }
    assert_match "mm-proj-404", error.message
    assert_not_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models/mm-goal-91/refresh"

    all = owner { Memory::MentalModels.new.refresh }
    assert_equal Memory::MentalModels.new.catalog.map(&:id).sort, all.sort
  end

  test "lists the catalog with what the server holds, and shows a page once it is written" do
    owner { Memory::MentalModels.new.sync }
    @fake.banks[BANK][:mental_models]["mm-proj-99"] = { "id" => "mm-proj-99", "name" => "projeto fechado" }

    listed = Memory::MentalModels.new.all.index_by(&:id)
    assert listed.fetch("mm-proj-91").held.present?
    assert_not listed.fetch("mm-proj-99").as_json["in_catalog"], "an orphan is listed until the next sync removes it"
    assert_equal [ false, nil ], listed.fetch("mm-proj-91").as_json.values_at("written", "refreshed_at")

    unwritten = Memory::MentalModels.new.find("mm-proj-91").as_json
    assert_nil unwritten["content"]
    assert_match "ainda não foi escrita", unwritten["note"]

    owner { Memory::MentalModels.new.refresh(%w[ mm-proj-91 ]) }
    shown = Memory::MentalModels.new.find("mm-proj-91").as_json

    assert_equal [ "[memória]", "2026-12-14T09:30:00Z", true ], shown.values_at("label", "refreshed_at", "written")
    assert_includes shown["content"], "Reforma da loja"
    assert_match "pista, não fato", shown["note"]
  end

  test "says a model it neither holds nor names is not one of Brain's, without asking the server for a foreign id" do
    [ "mm-proj-404", "modelo-do-servidor", "mm-../brain", "mm-proj-91 ", "" ].each do |id|
      assert_raises(Brain::Error::NotFound, id.inspect) { Memory::MentalModels.new.find(id) }
    end

    assert_requested :get, %r{/mental-models/mm-proj-404\z}, times: 1
    assert_not_requested :get, %r{/mental-models/(modelo|mm-\.\.)}
  end

  test "records what a sync did before the server failed partway, then says it is unavailable" do
    calls = 0
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models").to_return do
      (calls += 1) == 1 ? { body: { mental_model_id: "mm-goal-91" }.to_json } : { status: 500, body: { detail: "pg0" }.to_json }
    end

    assert_raises(Brain::Error::Validation) { owner { Memory::MentalModels.new.sync } }

    event = Event.where(eventable: MemorySetup.current).order(:id).last
    assert_equal [ "memory_setup_mental_models_synced", 1, true ], [ event.action, event.particulars["created"].size, event.particulars["failed"] ]
  end

  test "says the server is unavailable when it does not answer, or answers an error" do
    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models").to_raise(Errno::ECONNREFUSED)
    assert_match "não respondeu", assert_raises(Brain::Error::Validation) { Memory::MentalModels.new.all }.message

    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models").to_return(status: 500, body: { detail: "pg0" }.to_json)
    assert_raises(Brain::Error::Validation) { owner { Memory::MentalModels.new.sync } }
  end

  test "is refused while the memory extension is off" do
    extensions(:hindsight).update!(enabled: false)

    assert_match "não reflete", assert_raises(Brain::Error::Validation) { Memory::MentalModels.new.all }.message
    assert_not_requested :any, FakeHindsight::ROOT
  end

  private
    def owner(&)
      acting_as(:owner, &)
    end
end
