require "test_helper"

# A person's, a goal's and a project's "Leitura atual" and "Da memória" on the picked pages (P5-07c; pessoa D,
# planejamento F, goal B): the dossier carries the subject's model page in full mode, and the screens say the states —
# not written yet, the refresh failed, memory off (no block, the records footnote), the server down — never a guess.
# The JSON face carries the same model to every presence that may read.
class MemoryDossierPagesTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup do
    BrainMcp::Endpoint.reset!
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
    MemorySetup.create!(mode: "full", mental_models: true)
  end

  test "shows a person's leitura atual after Onde estamos, and Da memória last" do
    get dev_session_path
    store_excerpt
    sync_and_write
    get person_path("marina-demo")

    assert_response :success
    assert_select "[data-reading][data-state=written]"
    assert_select "[data-reading] .badge", text: "[memória]"
    assert_select "[data-reading]", text: /Leitura atual/
    assert_select "[data-reading]", text: /pista, não fato/
    assert_select "[data-reading]", text: /14\/12/

    assert_select "[data-memory] li[data-excerpt=SRC-0901] a.b-code", text: "SRC-0901"
    assert_select "[data-memory]", text: /Da memória/
    assert_select "[data-memory]", text: /pessoa:marina-demo/

    body = response.body
    assert_operator body.index("data-where"), :<, body.index("data-reading"), "the reading after Onde estamos"
    assert_operator body.index("data-decisions"), :<, body.index("data-memory"), "Da memória last"
    assert_operator body.index("data-documents"), :<, body.index("data-memory")
  end

  test "carries the model on the JSON face for every presence that may read" do
    sync_and_write
    owner = nil

    get dev_session_path
    get memory_dossier_path(format: :json), params: { ref: "marina-demo" }
    assert_response :success
    owner = response.parsed_body["data"]["model"]
    assert owner["written"]
    assert_equal "mm-pessoa-marina-demo", owner["id"]
    assert_includes owner["content"], "Marina-demo"
    assert_equal "[memória]", owner["label"]

    %i[ read write relay unattended ].each do |kind|
      get memory_dossier_path(format: :json), params: { ref: "marina-demo" }, headers: { "Authorization" => "Bearer #{mcp_token(kind)}" }
      assert_response :success, kind
      assert_equal owner, response.parsed_body["data"]["model"], kind
    end
  end

  test "carries no model below full mode on the JSON face, and no reading on the page" do
    MemorySetup.current.update!(mode: "embed")
    get dev_session_path
    store_excerpt
    get memory_dossier_path(format: :json), params: { ref: "marina-demo" }
    assert_response :success
    assert_nil response.parsed_body["data"]["model"]

    get person_path("marina-demo")
    assert_response :success
    assert_select "[data-reading]", count: 0
    # the excerpts are memory on, embed included
    assert_select "[data-memory]", text: /Da memória/
    assert_select "[data-where]", text: /Montado dos registros e da memória\./
  end

  test "says the page is not written yet" do
    get dev_session_path
    acting_as(:owner) { Memory::MentalModels.new.sync }
    get person_path("marina-demo")

    assert_select "[data-reading][data-state=unwritten]"
    assert_select "[data-reading]", text: /ainda não foi escrita/
  end

  test "says the server is down on both cards, and the page never raises" do
    get dev_session_path
    stub_request(:get, "http://127.0.0.1:8890/v1/default/banks/brain/mental-models/mm-pessoa-marina-demo").to_raise(Errno::ECONNREFUSED)
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/memories/recall").to_raise(Errno::ECONNREFUSED)
    get person_path("marina-demo")

    assert_response :success
    assert_select "[data-reading][data-state=unavailable]", text: /O servidor de memória não respondeu/
    assert_select "[data-memory][data-state=unavailable]"
    assert_select "[data-where]", text: /Montado dos registros\./
  end

  test "leaves the owner's page without a reading or a memory, though memory is full" do
    get dev_session_path
    sync_and_write
    get person_path("voce")

    assert_response :success
    assert_select "[data-reading]", count: 0
    assert_select "[data-memory]", count: 0
    assert_select "[data-where]", count: 0
  end

  test "draws neither card while memory is off, asking nothing of it" do
    MemorySetup.current.update!(mode: "none")
    get dev_session_path
    get memory_dossier_path(format: :json), params: { ref: "marina-demo" }
    assert_response :success
    assert_nil response.parsed_body["data"]["model"]
    get person_path("marina-demo")

    assert_response :success
    assert_select "[data-reading]", count: 0
    assert_select "[data-memory]", count: 0
    assert_select "[data-where]", text: /Montado dos registros\./
    assert_not_requested :any, FakeHindsight::ROOT
  end

  test "shows the goal's own leitura atual on Visão, and nothing on the other tabs" do
    get dev_session_path
    sync_and_write
    get goal_path("GOAL-91")

    assert_response :success
    assert_select "[data-reading][data-state=written]"
    assert_select "[data-reading]", text: /Primeiro ponto sem sustos/
    assert_select "[data-memory]", text: /goal:GOAL-91/

    body = response.body
    assert_operator body.index("data-goal-why"), :<, body.index("data-reading")
    assert_operator body.index("data-plan-history"), :<, body.index("data-memory")

    get goal_path("GOAL-91", aba: "projetos")
    assert_select "[data-reading]", count: 0
    assert_select "[data-memory]", count: 0
  end

  test "shows the chosen project's leitura atual on Planejamento" do
    get dev_session_path
    sync_and_write
    get planning_path

    assert_response :success
    assert_select "[data-reading][data-state=written]"
    assert_select "[data-reading]", text: /Reforma da loja/
    assert_select "[data-memory]", text: /proj:PROJ-91/

    get project_path("PROJ-92")
    assert_select "[data-reading][data-state=written]"
    assert_select "[data-memory]", text: /proj:PROJ-92/
  end

  private
    def store_excerpt
      Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory",
        title: "encomenda", content: "marina-demo acertou o prazo da encomenda de Natal") ], bank: "memory")
    end

    def sync_and_write
      acting_as(:owner) { Memory::MentalModels.new.sync }
      acting_as(:owner) { Memory::MentalModels.new.refresh }
    end
end
