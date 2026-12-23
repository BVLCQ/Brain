require "test_helper"

# A task the owner dropped, asked for again (D-11, #70; Task::OpenableAgain): the same title or the same source is his "no"
# again, so an agent alone and an unattended run get a proposal and the dropped task's code; one only alike is opened, with
# that code as a warning. He, and a relay with his words, open at once.
class TaskOpenedAgainTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  LINK = "https://forno.example/pedidos/12"

  setup do
    @tokens = { agent: mcp_token(:write), unattended: mcp_token(:unattended), relay: mcp_token(:relay) }
    @dropped = acting_as(:agent) { Task.open(title: "Comprar lenha de eucalipto", prov: "observado", source: "SRC-0904") }
    acting_as(:owner) { @dropped.drop(reason: "já temos") }
  end

  %i[ agent unattended ].each do |who|
    { "the same title, written another way" => { title: "comprar LENHA de eucalipto.", source: "SRC-0901" },
      "the same source, with another title" => { title: "Falar com o lenhador", source: "src-904" } }.each do |name, given|
      test "proposes, and opens nothing, when #{who} asks for #{name}" do
        assert_no_difference(-> { Task.count }) { open_task(who, **given) }
        assert_response :success, response.body
        data = response.parsed_body["data"]
        proposal = Proposal.find_by!(code: data["proposal"])
        assert_equal [ @dropped.code, @dropped, "outro", "aberta" ], [ data["dropped"], proposal.target, proposal.kind, proposal.status ]
        assert_match(/Nada foi criado: o dono descartou #{@dropped.code}/, response.parsed_body["summary"])
        assert_includes proposal.summary, given[:title]

        assert_no_difference(-> { Proposal.count }) { open_task(who, **given) }
        assert_equal proposal.code, response.parsed_body.dig("data", "proposal"), "one open item for it"
      end
    end

    test "opens for #{who} one that is only alike, and names what he dropped" do
      assert_difference(-> { Task.count }, 1) { open_task(who, title: "Comprar lenha de eucalipto seca", source: "SRC-0901") }
      assert_match(/parecida, #{@dropped.code}/, response.parsed_body["warnings"].sole)

      open_task(who, title: "Trocar a lâmpada do salão", source: "SRC-0901")
      assert_nil response.parsed_body["warnings"]
    end
  end

  test "says the same by MCP" do
    answer, error = mcp_call("brain_tasks", { action: "open", params: { title: "Comprar lenha de eucalipto", prov: "observado", source: "SRC-0901" } }, token: @tokens[:agent])
    assert_not error, answer.inspect
    assert_equal @dropped.code, answer.dig("data", "dropped")
  end

  test "opens it once he accepts, for that title alone, and asks again once he drops it again" do
    ask = -> { open_task(:agent, title: "Comprar lenha de eucalipto", source: "SRC-0901") }
    ask.()
    acting_as(:owner) { Proposal.find_by!(code: response.parsed_body.dig("data", "proposal")).accept }

    assert_no_difference(-> { Task.count }) { open_task(:agent, title: "Falar com o lenhador", source: "SRC-0904") }
    assert_difference(-> { Task.count }, 1) { ask.() }
    acting_as(:owner) { Task.last.drop(reason: "não mesmo") }
    assert_no_difference(-> { Task.count }) { ask.() }
  end

  test "does not ask him again for the reason he rejected, and does for another source" do
    ask = ->(source) { open_task(:agent, title: "Comprar lenha de eucalipto", source:) }
    ask.("SRC-0901")
    acting_as(:owner) { Proposal.find_by!(code: response.parsed_body.dig("data", "proposal")).reject(reason: "não") }

    ask.("SRC-0901")
    assert_equal "validation", response.parsed_body.dig("error", "code")
    ask.("SRC-0902")
    assert_response :success, response.body
  end

  test "takes a link for a source, and a loose word or another pull of the channel for none" do
    acting_as(:agent) { Task.open(title: "Responder ao pedido", prov: "observado", source: LINK) }.then { |task| acting_as(:owner) { task.drop(reason: "spam") } }
    acting_as(:agent) { Task.open(title: "Varrer o salão", prov: "observado", source: "slack") }.then { |task| acting_as(:owner) { task.drop(reason: "feito") } }
    another = acting_as(:agent) { Original.snapshot(key: originals(:slack_forno).key, content: "Outro dia no canal", source: "slack") }

    assert_no_difference(-> { Task.count }) { open_task(:agent, title: "Ligar para o cliente", source: LINK) }
    assert_difference(-> { Task.count }, 2) do
      open_task(:agent, title: "Trocar o avental", source: "slack")
      open_task(:agent, title: "Pesar o fermento", source: another.code)
    end
  end

  test "is the owner's drop alone: one dropped by nobody's word of his opens" do
    opened = acting_as(:agent) { Task.open(title: "Medir a estufa", prov: "observado", source: "SRC-0902") }
    acting_as(:system) { opened.drop(reason: "repetida") }
    assert_predicate opened.reload, :dropped?

    assert_difference(-> { Task.count }, 1) { open_task(:agent, title: "Medir a estufa", source: "SRC-0902") }
  end

  test "opens at once for the owner and for a relay with his words" do
    assert_difference(-> { Task.count }, 1) { open_task(:relay, title: "Comprar lenha de eucalipto", source: "SRC-0904", quote: "ok") }
    acting_as(:owner) { assert_kind_of Task, Task.open_or_propose(title: "Comprar lenha de eucalipto", not_duplicate_of: [ Task.last ]) }
  end

  private
    def open_task(who, **given)
      post "/tarefas.json", params: { prov: "observado", **given }.to_json, headers: { "Content-Type" => "application/json", "Authorization" => "Bearer #{@tokens[who]}" }
    end
end
