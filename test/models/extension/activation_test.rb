require "test_helper"

# What turning an extension on does, shown first (spec/11 §5.6; pick A of `ext-cadeia`): the chain in the order it turns
# on, the permissions of what turns on summed from the manifests (R3), and each door, asked the first time and restored
# after (O-07). Over the fake graph of the extensions fixtures.
class Extension::ActivationTest < ActiveSupport::TestCase
  GRAPH = YAML.load_file(Rails.root.join("test/fixtures/files/extension_graph.yml")).freeze

  setup do
    @official = Brain::Extensions.registry
    @registry = Brain::Extensions.registry = Brain::Extensions::Registry.new
    GRAPH.each do |name, fields|
      @registry.add(Brain::Extensions::Manifest.parse({ "name" => name, "requires_brain" => ">=3.0 <4" }.merge(fields)))
    end
  end

  teardown do
    Brain::Extensions.registry = @official
  end

  test "turns on for another voice only what the dialog has nothing to show him of, a chain among it" do
    acting_as(:owner) { extensions(:hindsight).turn_on }

    %i[ agent relay ].each do |who|
      error = assert_raises(Brain::Error::ForbiddenPresence) { acting_as(who) { Extension::Activation.new("recall_lite").turn_on(**provenance_of(who)) } }
      assert_match "outra extensão, que seria desligada", error.message
      assert_equal %w[ hindsight ], Extension.on.pluck(:name)

      doubted = Extension::Activation.new("google").tap { it.define_singleton_method(:doubts) { { "Google" => [ "um texto" ] } } }
      assert_match "uma dúvida da checagem", assert_raises(Brain::Error::ForbiddenPresence) { acting_as(who) { doubted.refuse_unseen } }.message
    end

    chain = %w[ google opportunities opportunity_drive ]
    assert_equal chain, acting_as(:agent) { Extension::Activation.new("opportunity_drive").turn_on(**provenance_of(:agent)) }
    assert_equal %w[ recall_lite ], acting_as(:owner) { Extension::Activation.new("recall_lite").turn_on }, "he is shown what goes off"
  end

  test "lists the chain in the order it turns on, with what is on already, and this one last" do
    acting_as(:owner) { extensions(:google).turn_on }
    activation = Extension::Activation.new("opportunity_drive")

    assert_equal [ [ "google", true ], [ "opportunities", false ], [ "opportunity_drive", false ] ], activation.steps.map { [ it.name, it.on ] }
    assert_equal %w[ opportunities opportunity_drive ], activation.turning_on
    assert_nil activation.refusal
    assert_not activation.immediate?, "a chain of two opens the dialog"
  end

  test "turns a lone extension with nothing to ask on at once" do
    activation = Extension::Activation.new("processes")

    assert_equal %w[ processes ], activation.turning_on
    assert activation.immediate?
  end

  test "sums the permissions of what turns on, from the manifests" do
    assert_equal [ "Roda 3 rotinas" ], Extension::Activation.new("opportunity_drive").permissions
  end

  test "says why it cannot turn on, and turns on nothing then" do
    { "loaves" => "não está carregada", "reports" => "vem de hindsight e recall_lite" }.each do |name, why|
      activation = Extension::Activation.new(name)

      assert_match why, activation.refusal, name
      assert_empty activation.turning_on, name
      assert_not activation.immediate?, name
    end
  end

  test "shows a second memory provider's swap first: the outgoing one goes off, what requires it by name with it" do
    acting_as(:owner) { extensions(:hindsight).turn_on }
    acting_as(:owner) { extensions(:reports).turn_on }
    activation = Extension::Activation.new("recall_lite")

    assert_equal %w[ recall_lite ], activation.turning_on
    assert_equal %w[ hindsight ], activation.turning_off, "reports stays on: recall_lite meets memory.recall"
    assert_equal [ [ "hindsight", true, true ], [ "recall_lite", false, false ] ], activation.steps.map { [ it.name, it.on, it.off ] }
    assert_not activation.immediate?, "a swap of memory providers opens the dialog"

    before = Event.maximum(:id)
    acting_as(:owner) { Extension.turn_on("recall_lite") }
    assert_equal activation.turning_off, Event.where(id: (before + 1).., action: "extension_disabled").order(:id).map { it.particulars["extension"] },
      "the dialog lists what the switch turns off"
  end

  test "counts the Revisão items of what goes off with the swap (O-06)" do
    acting_as(:owner) { extensions(:hindsight).turn_on }
    queue = Object.new.tap { it.define_singleton_method(:items_of) { |names| names == %w[ hindsight ] ? %i[ ask_a ask_b ] : [] } }

    assert_equal %i[ ask_a ask_b ], Extension::Activation.new("recall_lite", queue:).waiting
    assert_empty Extension::Activation.new("processes", queue:).waiting, "nothing goes off, nothing leaves the queue"
  end

  test "turns the first memory provider on at once, with no swap" do
    activation = Extension::Activation.new("hindsight")

    assert_empty activation.turning_off
    assert activation.immediate?
  end

  test "says that an extension that is on needs nothing more" do
    acting_as(:owner) { extensions(:processes).turn_on }
    activation = Extension::Activation.new("processes")

    assert_equal [ [ "processes", true ] ], activation.steps.map { [ it.name, it.on ] }
    assert_empty activation.turning_on
    assert_not activation.immediate?
  end
end

# The permissions summed from manifests (R3), in plain words: reads, records, doors, routines and connections.
class Extension::PermissionsTest < ActiveSupport::TestCase
  include TestExtension

  test "says what the test extension reads, keeps, declares and runs" do
    lines = Extension::Permissions.new([ Brain::Extensions.registry.manifest("batches") ]).lines

    assert_equal [ "Lê tarefas", "Guarda só os registros dela (BATCH-)", "Porta: Quadro de fornadas · cada envio passa por você",
      "Roda 1 rotina", "Traz 1 skill, um texto que o agente segue: oven" ], lines
  end

  test "names another extension's records by its title, the Core's scopes by name, and connections as Privacidade does" do
    manifests = %w[ opportunities hindsight ].map { Brain::Extensions.registry.manifest(it) }
    lines = Extension::Permissions.new(manifests).lines

    assert_includes lines, "Lê áreas, pessoas, o planejamento e os registros de Processos"
    assert_includes lines, "Conecta-se a servidor de memória, teste de um servidor de memória e decisor da memória"
  end

  test "names the pages of the Core's a package puts a button on" do
    assert_includes Extension::Permissions.new([ Brain::Extensions.registry.manifest("reports") ]).lines, "Põe um botão na página de cada pessoa e na página de cada projeto"
  end

  test "says when a set of extensions does nothing outside itself" do
    assert_equal [ "Não lê nada fora dela, não guarda registros e não se conecta a nada." ],
      Extension::Permissions.new([ Brain::Extensions::Manifest.parse("name" => "levain", "version" => "1.0.0", "requires_brain" => ">=3.0") ]).lines
  end
end
