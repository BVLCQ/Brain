require "test_helper"

# What he let an agent do with "liberar sempre" he can withdraw, always (#138): each way there is, from the grant to the
# allow-list of the next run Brain starts. In a fake home (FakeHarnessMachine); the agent never runs.
class Harness::PermissibleTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  RULE = "mcp__github__get_issue"
  URL = FakeHarnessMachine::URL
  PROV = { prov: "observado", source: "SRC-0901" }.freeze

  setup do
    @machine = @harness_machine.install_cli
    @machine.install_program("claude-code")
    @harness, @question = harnesses(:claude_code), questions(:github_issue)
  end

  # [ who withdraws, how ]
  WAYS = {
    "Tirar, by him" => -> { acting_as(:owner) { @harness.withdraw_rule(RULE) } },
    "Tirar, by an agent relaying him" => -> { acting_as(:relay) { @harness.withdraw_rule(RULE) } },
    "Tirar, by an agent alone" => -> { acting_as(:agent) { @harness.withdraw_rule(RULE, **PROV) } },
    "Tirar, by Auto-sync" => -> { acting_as(:unattended) { @harness.withdraw_rule(RULE, **PROV) } },
    "Desconectar and Conectar" => -> { acting_as(:owner) { @harness.disconnect }; reconnect }
  }.freeze

  WAYS.each do |way, act|
    test "leaves a rule granted and applied out of the next run once withdrawn: #{way}" do
      grant_and_apply
      assert_includes next_run_tools, RULE

      instance_exec(&act)

      assert_not_includes next_run_tools, RULE
      assert_empty @harness.held_rules
      event = @harness.events.where(action: "harness_rules_withdrawn").sole
      assert_equal({ "agent" => "Claude Code", "rules" => [ RULE ] }, event.particulars)
      assert_equal :irreversible, event.undo_state
      assert_equal [ "aplicada", "liberar sempre" ], [ @question.reload.status, @question.answer ], "the history of the answer stays"
    end
  end

  test "takes a rule back with the answer until it is applied, and says where once it is" do
    acting_as(:owner) { @question.respond(answer: "liberar sempre") }
    acting_as(:owner) { @question.retract_answer(reason: "me enganei") }
    assert_not_includes next_run_tools, RULE

    grant_and_apply
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { @question.retract_answer(reason: "me enganei") } }
    assert_match(/a permissão que ela deu se tira em Configurações › Agentes/, error.message)
    assert_includes next_run_tools, RULE
  end

  # The allow-list is an argument of the program, given as it starts.
  test "lets a run already going end with what it started with, and gives the next one nothing" do
    grant_and_apply
    Harness::Session.run(@harness, prompt: "Id desta rodada: run-9107.", url: URL) { acting_as(:owner) { @harness.withdraw_rule(RULE) } }
    assert_includes @machine.calls.last.argv, RULE

    Harness::Session.run(@harness, prompt: "Id desta rodada: run-9107.", url: URL)
    assert_not_includes @machine.calls.last.argv, RULE
  end

  test "keeps the other rules, records nothing for one it does not hold, and refuses an agent's act with no source" do
    @harness.rules_file.write([ RULE, "Read" ])
    assert_raises(Brain::Error) { acting_as(:agent) { @harness.withdraw_rule(RULE) } }
    assert_equal [ RULE, "Read" ], @harness.allow_rules, "refused before the file is touched"

    assert acting_as(:owner) { @harness.withdraw_rule(RULE) }
    assert_equal [ "Read" ], @harness.allow_rules
    assert_no_difference(-> { Event.count }) { assert_not acting_as(:owner) { @harness.withdraw_rule(RULE) } }
  end

  test "says which answer brought each rule and when, and that it does not know of one it had from elsewhere" do
    @harness.rules_file.write([ "Read" ])
    acting_as(:owner) { @question.respond(answer: "liberar sempre", occurred_on: Date.new(2026, 12, 14)) }
    by_hand, answered = @harness.held_rules

    assert_equal [ "Read", nil, nil ], [ by_hand.rule, by_hand.question, by_hand.granted_on ]
    assert_equal [ RULE, @question, Date.new(2026, 12, 14) ], [ answered.rule, answered.question, answered.granted_on ]
    assert_equal "só a ferramenta get_issue do servidor github, com qualquer conteúdo (regra #{RULE})", answered.grant.held.to_s

    same = Question.record_denials([ Harness::AllowRule::Denial.new(tool: "Read", detail: nil) ], run: runs(:resumed_agent)).sole
    acting_as(:owner) { same.respond(answer: "liberar sempre") }
    assert_nil @harness.held_rules.first.question, "he allowed what it had already: the answer did not bring it"
  end

  test "asks him again at the next denial, and an answer from before the withdrawal keeps nothing alive" do
    grant_and_apply
    acting_as(:owner) { @harness.withdraw_rule(RULE) }

    again = Question.record_denials([ Harness::AllowRule::Denial.new(tool: RULE, detail: nil) ], run: runs(:resumed_agent)).sole
    assert again.newly_asked?
    acting_as(:owner) { again.respond(answer: "liberar sempre") }
    assert_equal again, @harness.held_rules.sole.question
    acting_as(:owner) { again.retract_answer(reason: "me enganei") }
    assert_empty @harness.allow_rules
  end

  # An undo passes no gate, so it gives nothing: not to him, not to an agent that relays him.
  %i[ owner relay ].each do |who|
    test "gives no rule back by undoing a retraction, whoever does it: #{who}" do
      answer(@question)
      retract(@question)
      undo_retraction(@question, who)
      assert_equal [ "respondida", [], :gone ], [ @question.reload.status, @harness.allow_rules, @question.grant_standing ]

      retract(@question)
      answer(@question)
      assert_equal [ RULE ], @harness.allow_rules, "answered again, through the gate, it is given"
      acting_as(:owner) { @harness.withdraw_rule(RULE) }
      assert_nil @question.reload.retraction.grant, "there is nothing left to take back"
    end
  end

  test "lets an answer that came back without its rule neither keep it alive nor be named as its origin" do
    other = another_question
    answer(@question, on: "2026-12-01")
    answer(other, on: "2026-12-05")
    retract(@question)
    undo_retraction(@question)
    assert_equal [ other, Date.new(2026, 12, 5) ], @harness.held_rules.sole.then { [ it.question, it.granted_on ] }

    retract(other)
    assert_empty @harness.allow_rules, "the first one stands, and grants nothing"
    undo_retraction(other)
    assert_empty @harness.allow_rules
  end

  test "names the day and the question of the last answer that found the rule missing" do
    answer(@question, on: "2026-12-01")
    retract(@question)
    answer(@question, on: "2026-12-10")
    assert_equal Date.new(2026, 12, 10), @harness.held_rules.sole.granted_on

    acting_as(:agent) { @question.apply(how: "usei a ferramenta", **PROV) }
    @harness.rules_file.write([])
    other = another_question
    answer(other, on: "2026-12-12")
    assert_equal other, @harness.held_rules.sole.question, "the line was taken out by hand, and this answer put it back"
    assert_equal :gone, @question.reload.grant_standing
    retract(other)
    assert_empty @harness.allow_rules
  end

  test "says that an old answer grants nothing once its rule was withdrawn, and given again by another" do
    grant_and_apply
    acting_as(:owner) { @harness.withdraw_rule(RULE) }
    other = another_question
    answer(other)

    assert_equal [ :gone, RULE ], [ @question.reload.grant_standing, other.grant_standing.rule ]
  end

  test "says that a rule was taken only when it was: a refused delete leaves no event, not even by Desconectar's own save" do
    @harness.rules_file.write([ RULE ])
    refusing = ->(*) { raise Harness::Refused.new(:unwritable) }

    replacing_in_rules_file(:delete, refusing) { assert_equal [ :unwritable ], acting_as(:owner) { @harness.disconnect }.refusals.values.map(&:reason) }
    replacing_in_rules_file(:remove, refusing) do
      assert_raises(Brain::Error::Validation) { acting_as(:owner) { @harness.withdraw_rule(RULE) } }
      @harness.touch
    end
    assert_equal [ RULE ], @harness.allow_rules
    assert_empty @harness.events.reload.where(action: "harness_rules_withdrawn")
  end

  test "sends him to Agentes when the question was dropped, as its answer no longer comes back" do
    answer(@question)
    acting_as(:owner) { @question.drop(reason: "não importa mais") }

    error = assert_raises(Brain::Error::Validation) { retract(@question) }
    assert_match(/foi descartada.*se tira em Configurações › Agentes/, error.message)
  end

  test "keeps the rules when the config folder changes, which is the same agent" do
    acting_as(:owner) { @harness.disconnect }
    reconnect
    grant_and_apply
    FileUtils.mkdir_p(File.join(@machine.root, "conta-demo"))
    acting_as(:owner) { @harness.change_config_folder("~/conta-demo", url: "http://127.0.0.1:3000") }
    perform_enqueued_jobs

    assert_equal [ RULE ], @harness.reload.allow_rules
  end

  test "takes the file and the empty folder away on Desconectar, and starts Conectar with none an older Brain left" do
    @harness.rules_file.write([ RULE ])
    acting_as(:owner) { @harness.disconnect }
    assert_not File.exist?(File.dirname(@harness.rules_file.path))

    @harness.rules_file.write([ RULE ])
    reconnect
    assert_empty @harness.allow_rules
    assert_equal 2, @harness.events.where(action: "harness_rules_withdrawn").count
  end

  test "says what he allowed stayed when its file will not go, the token revoked all the same" do
    @harness.rules_file.write([ RULE ])
    path = @harness.rules_file.path
    File.rename(path, "#{path}.real")
    File.symlink("#{path}.real", path)

    refusals = acting_as(:owner) { @harness.disconnect }.refusals
    assert_equal [ :link ], refusals.values.map(&:reason)
    assert_equal "rules", @harness.events.find_by!(action: "harness_disconnected").particulars["kept"]
    assert_empty @harness.events.where(action: "harness_rules_withdrawn"), "nothing was withdrawn, so nothing says so"
  end

  private
    def answer(question, on: nil) = acting_as(:owner) { question.reload.respond(answer: "liberar sempre", occurred_on: on&.to_date) }
    def retract(question) = acting_as(:owner) { question.reload.retract_answer(reason: "me enganei") }
    def undo_retraction(question, who = :owner) = acting_as(who) { question.events.where(action: "question_answer_retracted").order(:id).last.undo }

    # Another question of the same denial, waiting beside the first, as an import or a race may leave it.
    def another_question
      Question.create!(@question.attributes.except("id", "code", "created_at", "updated_at")
        .merge("status" => "aberta", "answer" => nil, "how" => nil, "answered_on" => nil, "dedupe_key" => "outra"))
    end

    def replacing_in_rules_file(name, body)
      real = Harness::RulesFile.instance_method(name)
      Harness::RulesFile.define_method(name, &body)
      yield
    ensure
      Harness::RulesFile.define_method(name, real)
    end

    def grant_and_apply
      acting_as(:owner) { @question.respond(answer: "liberar sempre") }
      acting_as(:agent) { @question.apply(how: "usei a ferramenta", **PROV) }
    end

    def reconnect
      acting_as(:owner) { @harness.reload.connect(scopes: %w[ read relay ], url: "http://127.0.0.1:3000") }
      perform_enqueued_jobs
      @harness.reload
    end

    def next_run_tools
      Harness::Restriction.new(@harness, prompt: "x", url: URL, work_dir: @machine.work_dir).allowed_tools
    end
end
