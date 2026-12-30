require "test_helper"

# An agent's merge asks the decider before the transaction that holds the act (#125): the call's rows in the egress
# register and in the usage record stay whatever the answer (H-06), nobody waits for SQLite's write lock while the
# provider thinks, and the pair is checked again once the answer is in.
class DeciderMergeTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  SYSTEMONE = "https://inference.hindsight.vectorize.io/v1/systemone"
  PAIR = { task_id: "TASK-0904", into: "TASK-0902", prov: "observado", source: "SRC-0001" }.freeze

  setup do
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => "2026-12-14T10:00:00-03:00" })
    Credential.create!(key: "memory.decider", value: "chave-decisor-demo-0003")
    @dup, @keep, @token = tasks(:das), tasks(:forno_novo), mcp_token(:write)
    @dup.update!(list: "waiting") # on `watching` the merge would be his to settle, with no decider asked (D-11)
    @outside = ApplicationRecord.connection.open_transactions
  end

  # [ what the provider does, what becomes of the merge ]
  ANSWERS = {
    "a yes" => [ ->(stub) { stub.to_return(body: DeciderMergeTest.answer("yes")) }, :merged ],
    "a no" => [ ->(stub) { stub.to_return(body: DeciderMergeTest.answer("no")) }, :refused ],
    "neither yes nor no" => [ ->(stub) { stub.to_return(body: DeciderMergeTest.answer("talvez")) }, :proposed ],
    "a failure" => [ ->(stub) { stub.to_return(status: 500) }, :proposed ],
    "a timeout" => [ ->(stub) { stub.to_timeout }, :proposed ],
    **[ Errno::ECONNREFUSED, OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Zlib::DataError ].to_h { |error|
      [ "a call that fails with #{error}", [ ->(stub) { stub.to_raise(error) }, :proposed ] ]
    },
    "a redirect that never ends" => [ ->(stub) { stub.to_return(status: 307, headers: { "Location" => SYSTEMONE }) }, :proposed ]
  }.freeze

  def self.answer(word) = JSON.generate(answers: { same_task: { answer: word, reason: "a mesma vistoria" } })

  ANSWERS.each do |name, (answers, outcome)|
    test "keeps what it sent to the decider listed after #{name}, over MCP and JSON" do
      answers.call(stub_request(:post, SYSTEMONE))

      assert_listed { merge_over_mcp }
      assert_equal outcome, outcome_now
      assert_match(/\AO decisor não decidiu: PROP-\d+ pede ao dono: Unificar TASK-0904 \(.+\) em TASK-0902\.\z/, @body["summary"]) if outcome == :proposed
      next if outcome == :merged

      assert_listed { merge_over_json }
      assert_equal outcome, outcome_now
      assert_response(outcome == :refused ? :unprocessable_content : :success)
    end
  end

  test "says there is no decider only when there is none, and names the open proposal as it is, not as it was asked" do
    stub_request(:post, SYSTEMONE).to_return(status: 500)
    acting_as(:agent) { Proposal.propose(kind: "descartar-acao", summary: "Repetida", target: @keep, into: @dup, prov: "observado", source: "SRC-0001") }

    merge_over_mcp
    assert_match(/\AO decisor não decidiu: (PROP-\d+) pede ao dono: Descartar TASK-0902 \(.+\) como duplicada de TASK-0904\.\z/, @body["summary"])
    assert_equal %w[ TASK-0902 TASK-0904 ], @body["data"].values_at("code", "into")

    MemorySetup.sole.destroy!
    merge_over_mcp
    assert_match(/\ASem decisor ligado: PROP-\d+ pede ao dono: Descartar TASK-0902/, @body["summary"])
  end

  test "asks with no transaction open" do
    open = nil
    stub_request(:post, SYSTEMONE).to_return do
      open = ApplicationRecord.connection.open_transactions
      { body: self.class.answer("yes") }
    end

    merge_over_mcp
    assert_equal @outside, open
    assert @dup.reload.merged?
  end

  # What another process changes while the decider thinks: its yes was about another pair, and its no too. A thread of its own has
  # neither the question's voice nor its writes refused, as another process.
  CHANGES = {
    "the duplicate's title" => [ -> { @dup.update_column(:title, "Outra coisa") }, /mudou enquanto o decisor julgava/ ],
    "the title of the one that stays" => [ -> { @keep.update_column(:title, "Outra coisa") }, /mudou enquanto o decisor julgava/ ],
    "the duplicate's people" => [ -> { acting_as(:owner) { @dup.involve("caio-demo") } }, /mudou enquanto o decisor julgava/ ],
    "the one that stays, closed" => [ -> { acting_as(:owner) { Task.find(@keep.id).close(how: "chegou") } }, /precisam estar abertas/ ],
    "the duplicate, merged by another" => [ -> { acting_as(:owner) { Task.find(@dup.id).merge(into: tasks(:forno)) } }, /precisam estar abertas/ ]
  }.freeze

  CHANGES.to_a.product(%w[ yes no ]).each do |(name, (change, refusal)), word|
    test "writes nothing on a #{word} about a pair that changed meanwhile: #{name}" do
      latest = nil
      stub_request(:post, SYSTEMONE).to_return do
        Thread.new { instance_exec(&change) }.join
        latest = Event.maximum(:id)
        { body: self.class.answer(word) }
      end

      assert_listed { merge_over_mcp }
      assert_match refusal, @body.dig("error", "message")
      assert_equal latest, Event.maximum(:id)
      assert_not @keep.events.exists?(action: "task_merged")
    end
  end

  # Known before the decider is asked, so nothing leaves for a merge that no answer could let through: [ what is wrong,
  # the params, the token's kind, the code of the refusal ].
  REFUSED = {
    "no provenance" => [ -> { }, { prov: nil }, :write, "validation" ],
    "a provenance that is none" => [ -> { }, { prov: "chute" }, :write, "usage" ],
    "a task into itself" => [ -> { }, { into: "TASK-0904" }, :write, "validation" ],
    "a task that is not there" => [ -> { }, { into: "TASK-9999" }, :write, "not_found" ],
    "a closed duplicate" => [ -> { @dup.update_column(:status, "fechada") }, {}, :write, "validation" ],
    "a closed task that stays" => [ -> { @keep.update_column(:status, "fechada") }, {}, :write, "validation" ],
    "an unattended run" => [ -> { }, {}, :unattended, "forbidden_presence" ],
    "a token that only reads" => [ -> { }, {}, :read, "forbidden_presence" ]
  }.freeze
  TOKENS = { write: { scopes: %w[ read write ], presence: "agent" }, unattended: { scopes: %w[ read write ], presence: "unattended" },
    read: { scopes: %w[ read ], presence: "agent" } }.freeze

  REFUSED.each do |name, (wrong, params, kind, code)|
    test "sends the decider nothing of a merge refused anyway, over MCP and JSON: #{name}" do
      asked = stub_request(:post, SYSTEMONE).to_return(body: self.class.answer("yes"))
      token = mcp_token(kind)
      instance_exec(&wrong)

      assert_no_difference([ -> { EgressEntry.count }, -> { Memory::Usage.count }, -> { Event.count }, -> { Proposal.count } ]) do
        mcp, = mcp_call("brain_tasks", { action: "merge", params: PAIR.merge(params).compact }, token:)
        merge_over_json(params, **TOKENS.fetch(kind))
        assert_equal [ code, code ], [ mcp, response.parsed_body ].map { it.dig("error", "code") }, [ mcp, response.body ].inspect
      end
      assert_not_requested asked
    end
  end

  test "asks nothing for the owner or a relay, who need no decider" do
    asked = stub_request(:post, SYSTEMONE).to_return(body: self.class.answer("no"))

    get dev_session_path
    post task_merge_path("TASK-0904"), params: { into: "TASK-0902" }
    assert_response :unprocessable_content
    mcp_call("brain_tasks", { action: "merge", params: PAIR, quote: "ok" }, token: mcp_token(:relay))
    assert @dup.reload.merged?

    assert_not_requested asked
    assert_equal 0, EgressEntry.count
  end

  private
    def merge_over_mcp
      @body, = mcp_call("brain_tasks", { action: "merge", params: PAIR }, token: @token)
    end

    def merge_over_json(params = {}, **token)
      Brain::BearerAuth.with_tokens("t" => TOKENS[:write].merge(token)) do
        post "#{task_merge_path("TASK-0904")}.json", params: PAIR.except(:task_id).merge(params).compact.to_json,
          headers: { "Content-Type" => "application/json", "Authorization" => "Bearer t" }
      end
    end

    def outcome_now
      if @dup.reload.merged? then :merged
      elsif Proposal.exists?(kind: "unificar-acao", target: @dup) then :proposed
      else :refused
      end
    end

    # One call, listed as it left and counted as a call.
    def assert_listed(&)
      assert_difference([ -> { EgressEntry.where(purpose: "memory.decider", allowed: true, payload_class: "owner_text").count },
        -> { Memory::Usage.where(source: "decider").count } ], 1, &)
    end
end
