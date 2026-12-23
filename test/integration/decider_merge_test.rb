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
    @outside = ApplicationRecord.connection.open_transactions
  end

  # [ what the provider does, what becomes of the merge ]
  ANSWERS = {
    "a yes" => [ ->(stub) { stub.to_return(body: DeciderMergeTest.answer("yes")) }, :merged ],
    "a no" => [ ->(stub) { stub.to_return(body: DeciderMergeTest.answer("no")) }, :refused ],
    "neither yes nor no" => [ ->(stub) { stub.to_return(body: DeciderMergeTest.answer("talvez")) }, :proposed ],
    "a failure" => [ ->(stub) { stub.to_return(status: 500) }, :proposed ],
    "a timeout" => [ ->(stub) { stub.to_timeout }, :proposed ],
    "a refused connection" => [ ->(stub) { stub.to_raise(Errno::ECONNREFUSED) }, :proposed ]
  }.freeze

  def self.answer(word) = JSON.generate(answers: { same_task: { answer: word, reason: "a mesma vistoria" } })

  ANSWERS.each do |name, (answers, outcome)|
    test "keeps what it sent to the decider listed after #{name}, over MCP and JSON" do
      answers.call(stub_request(:post, SYSTEMONE))

      assert_listed { merge_over_mcp }
      assert_equal outcome, outcome_now
      next if outcome == :merged

      assert_listed { merge_over_json }
      assert_equal outcome, outcome_now
      assert_response(outcome == :refused ? :unprocessable_content : :success)
    end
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

  # What changes while the decider thinks: its yes was about another pair, and its no too.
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
        instance_exec(&change)
        latest = Event.maximum(:id)
        { body: self.class.answer(word) }
      end

      assert_listed { merge_over_mcp }
      assert_match refusal, @body.dig("error", "message")
      assert_equal latest, Event.maximum(:id)
      assert_not @keep.events.exists?(action: "task_merged")
    end
  end

  test "asks nothing of a pair that cannot be merged, of a relay, of the owner or of an unattended run" do
    asked = stub_request(:post, SYSTEMONE).to_return(body: self.class.answer("yes"))

    mcp_call("brain_tasks", { action: "merge", params: PAIR.merge(into: "TASK-0904") }, token: @token)
    mcp_call("brain_tasks", { action: "merge", params: PAIR }, token: mcp_token(:unattended))
    mcp_call("brain_tasks", { action: "merge", params: PAIR }, token: mcp_token(:read))
    get dev_session_path
    post task_merge_path("TASK-0904"), params: { into: "TASK-0902" }
    assert_not @dup.reload.merged?
    mcp_call("brain_tasks", { action: "merge", params: PAIR, quote: "ok" }, token: mcp_token(:relay))
    assert @dup.reload.merged?

    assert_not_requested asked
    assert_equal 0, EgressEntry.count
  end

  private
    def merge_over_mcp
      @body, = mcp_call("brain_tasks", { action: "merge", params: PAIR }, token: @token)
    end

    def merge_over_json
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write ], presence: "agent" }) do
        post "#{task_merge_path("TASK-0904")}.json", params: PAIR.except(:task_id).to_json,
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
