require "test_helper"

# The namespace of a test-only memory provider whose answers each test sets.
module Fermento; end

# Routed recall (P1-07, P5-05, spec/05 §4): the record leg always, then the memory and knowledge legs of the one memory
# provider that is on; the routing, the abstention, the caps and the deadlines of Brain 2's router and hook (the routing
# cases of test_route.py `EmbedRouteHookTests`); every part labelled from the record its code names, and a code that names
# none never cited; a leg that fails is reported and skipped.
class Memory::RouterTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper, HttpTimeouts

  ROOT = Rails.root.join("test/fixtures/files/extensions")
  Recollection = Brain::Extensions::MemoryProvider::Recollection
  CONTEXT = "quando o forno a lenha foi conferido pela equipe?"
  MANUAL = "o que diz o manual do forno a lenha?"

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    Brain::Extensions::Loader.new(@registry).load(ROOT)
    require ROOT.join("caderno/app/models/caderno/provider.rb")
  end

  teardown do
    Brain::Extensions.registry = @official
    Fermento.send(:remove_const, :Probe) if Fermento.const_defined?(:Probe, false)
  end

  test "answers the memory leg, then the knowledge leg, from the provider that is on, each labelled from its record" do
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)

    recall = Memory::Router.new.recall(CONTEXT)

    assert_equal [ [ "memory", "SRC-0901", "[doc]", Date.new(2026, 12, 10) ], [ "knowledge", "SRC-0905", "[doc]", Date.new(2026, 12, 11) ] ],
      recall.parts.map { [ it.leg, it.code, it.label, it.on ] }
    assert_equal({ "record" => "empty", "memory" => "answered", "knowledge" => "answered" }, recall.legs)
    assert_not recall.none?
  end

  test "answers the same from every presence, and writes nothing" do
    Extension.create!(name: "caderno", version: "1.0.0", enabled: true)

    PRESENCE_CASES.each_key do |who|
      assert_no_difference -> { Event.count } do
        assert_equal %w[ SRC-0901 SRC-0905 ], acting_as(who) { Memory::Router.new.recall(CONTEXT).parts.map(&:code) }, who
      end
    end
  end

  test "answers from the records in every mode, and asks nobody when the provider is off, not installed, or memory is none" do
    asked = []
    provider = install_provider(enabled: false) { |bank| asked << bank; [ recollection(bank) ] }
    assert_off "off"

    provider.update!(enabled: true)
    MemorySetup.create!(mode: "none")
    assert_off "memory set to none"

    MemorySetup.delete_all
    provider.destroy!
    assert_off "registered, but not installed"
    assert_empty asked
  end

  test "asks the provider in every mode that keeps memory on" do
    install_provider(enabled: true) { |bank| [ recollection(bank) ] }

    %w[ embed full ].each do |mode|
      MemorySetup.create!(mode:)
      assert_equal %w[ memory knowledge ], Memory::Router.new.recall(CONTEXT).parts.map(&:leg), mode
      MemorySetup.delete_all
    end
  end

  test "reports a failing leg and keeps the others" do
    failing = nil
    install_provider(enabled: true) { |bank| bank == failing ? raise("caderno molhado") : [ recollection(bank) ] }

    { "knowledge" => %w[ memory ], "memory" => %w[ knowledge ] }.each do |bank, survivors|
      failing = bank
      recall = nil
      assert_error_reported(RuntimeError) { recall = Memory::Router.new.recall(MANUAL) }
      assert_equal survivors, recall.parts.map(&:leg), bank
      assert_equal "unavailable", recall.legs[bank]
    end
  end

  test "answers a question of state from the records when the memory server is down" do
    install_provider(enabled: true) { raise Brain::Extensions::MemoryProvider::Unavailable, "fora do ar" }

    recall = nil
    assert_error_reported(Brain::Extensions::MemoryProvider::Unavailable) { recall = Memory::Router.new.recall("quais os prazos do Caio-demo?") }
    assert_equal "TASK-0903", recall.parts.first.code
    assert_equal [ "answered", "unavailable", "unconfirmed" ], recall.legs.values_at("record", "memory", "knowledge")
  end

  test "drops an answer that breaks the contract" do
    install_provider(enabled: true) do |bank|
      if bank == "memory"
        [ recollection(bank), { bank:, code: "SRC-0902" }, "forno conferido", nil, recollection("knowledge", code: "SRC-0903"),
          Recollection.new(bank:, code: nil, label: "[doc]", excerpt: "sem código", score: 0.9),
          Recollection.new(bank:, code: "SRC-0902", label: "[doc]", excerpt: nil, score: 0.9) ]
      else
        "massa descansando"
      end
    end

    assert_equal [ [ "memory", "SRC-0901" ] ], Memory::Router.new.recall(CONTEXT).parts.map { [ it.leg, it.code ] }
  end

  test "never cites a code that names no standing record" do
    originals(:planta_reforma).update_columns(status: "descartado", discard_reason: "duplicado")
    install_provider(enabled: true) do |bank|
      bank == "memory" ? %w[ SRC-9999 TASK-0901 SRC-0902 DOC-0003 SRC-0901 ].map { recollection(bank, code: it, excerpt: "trecho #{it}") } : []
    end

    recall = Memory::Router.new.recall(CONTEXT)
    assert_equal %w[ SRC-0901 ], recall.parts.map(&:code)
    assert_equal "empty", recall.legs["knowledge"]
  end

  test "abstains below the threshold, and keeps a scoreless leg's order" do
    # The server's order is the older document first: a ranking by date would put SRC-0903 (newer) ahead.
    assert_operator Memory::Source.find(%w[ SRC-0902 ])["SRC-0902"].on, :<, Memory::Source.find(%w[ SRC-0903 ])["SRC-0903"].on
    install_provider(enabled: true) do |bank|
      if bank == "memory"
        [ 0.9, Memory::Router::MIN_SCORE - 0.01, Memory::Router::MIN_SCORE ].each_with_index.map do |score, index|
          recollection(bank, code: "SRC-090#{index + 1}", excerpt: "trecho #{index}", score:)
        end
      else
        [ recollection(bank, code: "SRC-0902", excerpt: "planta", score: nil), recollection(bank, code: "SRC-0903", excerpt: "receitas", score: nil) ]
      end
    end

    assert_equal [ [ "memory", "SRC-0901" ], [ "memory", "SRC-0903" ], [ "knowledge", "SRC-0902" ], [ "knowledge", "SRC-0903" ] ],
      Memory::Router.new.recall(CONTEXT).parts.map { [ it.leg, it.code ] }
  end

  test "keeps the most relevant scoreless result when the leg has room for one" do
    install_provider(enabled: true) do |bank|
      bank == "knowledge" ? [ recollection(bank, code: "SRC-0902", excerpt: "planta", score: nil), recollection(bank, code: "SRC-0903", excerpt: "receitas", score: nil) ] : []
    end

    assert_equal [ [ "knowledge", "SRC-0902" ] ], Memory::Router.new.recall(MANUAL, limit: 1).parts.map { [ it.leg, it.code ] }
  end

  test "says Não consta when nothing passes the threshold" do
    install_provider(enabled: true) { |bank| bank == "memory" ? [ recollection(bank, score: 0.3), recollection(bank, code: "SRC-0902", score: 0.25) ] : [] }

    recall = Memory::Router.new.recall(CONTEXT)
    assert recall.none?
    assert_equal [ "empty", "empty", "unconfirmed" ], recall.legs.values_at("record", "memory", "knowledge")
  end

  test "gives a literal question at most two excerpts, and any other at most three" do
    install_provider(enabled: true) do |bank|
      bank == "memory" ? (1..4).map { recollection(bank, code: "SRC-090#{it}", excerpt: "trecho #{it}", score: 1 - it / 10.0) } : []
    end

    assert_equal %w[ SRC-0901 SRC-0902 ], Memory::Router.new.recall("o que exatamente foi dito sobre o forno?").parts.map(&:code)
    assert_equal %w[ SRC-0901 SRC-0902 SRC-0903 ], Memory::Router.new.recall("qual a nossa estratégia de preços da padaria?").parts.map(&:code)
  end

  test "joins the records and the banks for a question about a person, up to five parts" do
    install_provider(enabled: true) do |bank|
      (1..5).map { recollection(bank, code: "SRC-090#{it}", excerpt: "#{bank} #{it}", score: 0.9) }
    end

    parts = Memory::Router.new.recall("quais os prazos do Caio-demo?").parts
    assert_equal [ "record", "memory", "memory", "memory", "knowledge" ], parts.map(&:leg)
    assert_equal "TASK-0903", parts.first.code
  end

  test "asks the banks the question and the question with the person's other names" do
    queries = []
    install_provider(enabled: true) { |bank, question| queries << [ bank, question ]; [] }

    Memory::Router.new.recall("o que está atrasado com a Mari-demo?")
    assert_equal [ "o que está atrasado com a Mari-demo?", "o que está atrasado com a Mari-demo? Marina-demo marina-demo Mari-demo" ],
      queries.select { it.first == "memory" }.map(&:last)
  end

  test "answers a question about a named record, or a short one naming nobody, from the records alone" do
    asked = []
    install_provider(enabled: true) { |bank| asked << bank; [ recollection(bank) ] }

    recall = Memory::Router.new.recall("como está a TASK-0901?")
    assert_equal [ "TASK-0901" ], recall.parts.map(&:code)
    assert_equal [ "answered", "skipped", "skipped" ], recall.legs.values_at("record", "memory", "knowledge")

    assert_equal [ "skipped", "skipped" ], Memory::Router.new.recall("forno?").legs.values_at("memory", "knowledge")
    assert_empty asked

    Memory::Router.new.recall("o que exatamente diz a TASK-0901?")
    assert_equal %w[ memory knowledge ], asked, "a literal question still asks the banks"
  end

  test "labels a decision part from the decision, and marks one another superseded" do
    install_provider(enabled: true) do |bank|
      bank == "memory" ? [ recollection(bank, code: "DEC-0901", excerpt: "manter a lenha", score: 0.95), recollection(bank, code: "DEC-0902", excerpt: "forno misto", score: 0.7) ] : []
    end

    parts = Memory::Router.new.recall(CONTEXT).parts
    assert_equal [ [ "DEC-0902", "[observado]", "vale", nil ], [ "DEC-0901", "[declarado]", "supercedado", "DEC-0902" ] ],
      parts.map { [ it.code, it.label, it.status, it.superseded_by ] }
  end

  test "cuts a long excerpt and drops one that repeats another" do
    install_provider(enabled: true) do |bank|
      if bank == "memory"
        [ recollection(bank, excerpt: "a" * 500), recollection(bank, code: "SRC-0902", excerpt: "Forno aceso.") ]
      else
        [ recollection(bank, code: "SRC-0903", excerpt: "forno aceso") ]
      end
    end

    assert_equal [ "#{"a" * 400}…", "Forno aceso." ], Memory::Router.new.recall(CONTEXT).parts.map(&:excerpt)
  end

  test "hands back excerpts with line and paragraph separators intact" do
    excerpt = "forno conferido às 5h\u0085por heitor-demo"
    install_provider(enabled: true) { |bank| bank == "memory" ? [ recollection(bank, excerpt:) ] : [] }

    assert_equal [ excerpt ], Memory::Router.new.recall("forno  conferido por quem?").parts.map(&:excerpt)
  end

  test "bounds each leg by its deadline, so a server out of time costs only that leg" do
    Brain::Extensions.registry = @official
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
    Hindsight::Provider.store([ document("SRC-0901", "memory", "heitor-demo conferiu o forno a lenha") ], bank: "memory")
    Hindsight::Provider.store([ document("SRC-0905", "knowledge", "forno a lenha: varrer as brasas") ], bank: "knowledge")
    stub_request(:post, %r{/banks/brain/memories/recall\z}).to_timeout

    recall = nil
    timeouts = capturing_http_timeouts do
      assert_error_reported(Brain::Extensions::MemoryProvider::Unavailable) do
        recall = Memory::Router.new(deadlines: { memory: 0.5, knowledge: 0.75 }).recall("o que diz o manual do forno a lenha?")
      end
    end

    assert_equal [ [ "knowledge", "SRC-0905" ] ], recall.parts.map { [ it.leg, it.code ] }
    assert_equal [ "unavailable", "answered" ], recall.legs.values_at("memory", "knowledge")
    assert_equal 2, timeouts.size
    assert timeouts.first[:read_timeout] <= 0.5 && timeouts.last[:read_timeout] <= 0.75, timeouts.inspect
    assert timeouts.all? { it[:open_timeout] <= it[:read_timeout] }, timeouts.inspect
  end

  test "asks the knowledge bank only when the memory leg answered, or for a document" do
    asked = []
    memory = nil
    install_provider(enabled: true) { |bank| asked << bank; bank == "memory" ? memory.call : [ recollection(bank, code: "SRC-0905", score: nil) ] }

    nothing = { "no result" => -> { [] }, "one under the cut" => -> { [ recollection("memory", score: Memory::Router::MIN_SCORE - 0.01) ] },
      "one that names no standing record" => -> { [ recollection("memory", code: "SRC-9999") ] } }
    nothing.each do |what, answer|
      memory = answer
      asked.clear
      recall = Memory::Router.new.recall(CONTEXT)
      assert_equal [ true, "empty", "unconfirmed", "unconfirmed" ], [ recall.none?, *recall.legs.values_at("memory", "knowledge"), recall.no_answer ], what
      assert_equal %w[ memory ], asked, what

      assert_equal [ %w[ SRC-0905 ], "answered" ], Memory::Router.new.recall(MANUAL).then { [ it.parts.map(&:code), it.legs["knowledge"] ] }, what
    end

    memory = -> { [ recollection("memory") ] }
    assert_equal %w[ SRC-0901 SRC-0905 ], Memory::Router.new.recall(CONTEXT).parts.map(&:code)
  end

  test "says nothing of the reference documents when there is none, or it was discarded" do
    install_provider(enabled: true) { [] }

    [ { status: "descartado", discard_reason: "duplicado" }, { reference: false } ].each do |gone|
      Original.transaction do
        Original.where(reference: true).update_all(gone)
        recall = Memory::Router.new.recall(CONTEXT)
        assert_equal [ "empty", "none" ], [ recall.legs["knowledge"], recall.no_answer ], gone.inspect
        raise ActiveRecord::Rollback
      end
    end
    assert_equal "unconfirmed", Memory::Router.new.recall(CONTEXT).no_answer
  end

  # What stays unsolved (ADR-0013 items 1 and 5): a server of nearest neighbours answers with the nearest there is. A wrong
  # document recorded at 0.557 passes the 0.40 cut, and the playbook then comes with it; and to a question that asks for a
  # document, the nearest one is cited whether it answers or not.
  test "still cites the nearest documents when a wrong one passes the cut, or when a document is asked for: the known gap" do
    Brain::Extensions.registry = @official
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new(nearest: true))
    Hindsight::Provider.store([ document("SRC-0905", "knowledge", "forno a lenha: varrer as brasas") ], bank: "knowledge")

    assert Memory::Router.new.recall("qual a cor preferida do gato do vizinho?").none?, "nothing in the memory bank"
    assert_equal [ "SRC-0905" ], Memory::Router.new.recall("o que diz o manual do gato do vizinho?").parts.map(&:code)

    Hindsight::Provider.store([ document("SRC-0901", "memory", "heitor-demo conferiu o forno a lenha") ], bank: "memory")
    assert_operator FakeHindsight::NEAREST_FLOOR, :>=, Memory::Router::MIN_SCORE
    assert_equal [ [ "memory", "SRC-0901" ], [ "knowledge", "SRC-0905" ] ],
      Memory::Router.new.recall("qual a cor preferida do gato do vizinho?").parts.map { [ it.leg, it.code ] }
  end

  test "answers nothing from the banks when no provider is registered" do
    recall = Memory::Router.new(registry: Brain::Extensions::Registry.new).recall(CONTEXT)
    assert recall.none?
    assert_equal [ "off", "off" ], recall.legs.values_at("memory", "knowledge")
  end

  private
    # Registers a provider, as the test-only extension `fermento`, that answers each bank with the block, and installs it.
    def install_provider(enabled:, &answer)
      probe = Object.new
      probe.define_singleton_method(:recall) { |question, bank:, limit:| answer.call(bank, question) }
      Fermento.const_set(:Probe, probe)

      manifest = Brain::Extensions::Manifest.parse("name" => "fermento", "version" => "1.0.0", "requires_brain" => ">=3.0 <4",
        "capabilities" => [ "memory.recall" ])
      Brain::Extensions::Points.new(@registry, @registry.add(manifest)).memory_provider :fermento, provider: "Fermento::Probe"
      Extension.create!(name: "fermento", version: "1.0.0", enabled:)
    end

    def recollection(bank, code: "SRC-0901", excerpt: nil, score: 0.9)
      Recollection.new(bank:, code:, label: "[observado]", excerpt: excerpt || "#{bank}: heitor-demo conferiu o forno", score:)
    end

    def document(id, bank, content)
      Brain::Extensions::MemoryProvider::Document.new(id:, bank:, title: id, content:)
    end

    def assert_off(message)
      recall = Memory::Router.new.recall("o que está atrasado?")
      assert_equal [ "record" ], recall.parts.map(&:leg).uniq, message
      assert_equal [ "answered", "off", "off" ], recall.legs.values_at("record", "memory", "knowledge"), message
    end
end
