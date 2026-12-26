require "test_helper"

# One question decides everything about a door's approval (#374; spec/02 §Approval, spec/06 §2): would the runner still
# accept it for a run? While it would, the owner can withdraw it and Atividade offers that; once it would not, it is spent
# and says why. Each state is met here with each thing done to it, by each voice, on the `google` extension's Drive door
# with a scripted agent.
class DoorApprovalTest < ActionDispatch::IntegrationTest
  include ConnectedAgent, DiskFixtures

  CONTENT = "- Broa de milho: 31 vendas\n".freeze
  REQUIRED = "Drive: precisa da aprovação do dono"
  WITHDRAWN = "Drive: a aprovação deste envio foi retirada, e ele não sai mais — mostre o conteúdo ao dono, peça outra aprovação e comece um envio novo"
  SPENT = "Drive: a aprovação já foi usada num envio que deu certo — mostre o conteúdo ao dono e aprove de novo"
  NO_UNDO = /\Aapproval_granted: não se desfaz — a aprovação já foi usada/
  GATE, FORBIDDEN = Brain::Error::GateRequired, Brain::Error::ForbiddenPresence
  # What the owner, in person or relayed, gets: done, or refused in these words.
  OUTCOMES = {
    not_run: { withdraw: :done, fresh_run: :done },
    failed: { withdraw: :done, retry: :done, fresh_run: :done },
    failed_for_good: { withdraw: :done, retry: /não reportou o arquivo/, fresh_run: :done },
    ok: { withdraw: NO_UNDO, retry: /esta deu certo/, fresh_run: SPENT },
    withdrawn: { withdraw: /já foi desfeito/, retry: WITHDRAWN, fresh_run: REQUIRED }
  }.freeze

  setup do
    get dev_session_path
    @harness_machine.install_program("claude-code")
    connect_agent
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ drive ]) }
    @drive = DoorSetting.find_by!(door: "drive")
    @sent = 0
  end

  test "takes a withdrawal, a retry and a new run while the runner accepts the approval, and says why once it does not" do
    OUTCOMES.each do |state, acts|
      acts.each do |act, outcome|
        %i[ owner relay ].each do |who|
          in_state(state)
          told = try(act, who)
          outcome == :done ? assert_equal(:done, told, [ state, act, who ].inspect) : assert_match(outcome, told.message, [ state, act, who ].inspect)
        end
      end
    end
  end

  test "lets no agent alone and no unattended run withdraw an approval in force or run a door under it" do
    OUTCOMES.each do |state, acts|
      acts.each_key do |act|
        { agent: GATE, unattended: FORBIDDEN }.each do |who, refusal|
          in_state(state)
          expected = act == :withdraw && %i[ ok withdrawn ].include?(state) ? Event::Undoable::Refused : refusal
          runs = EgressEntry.door_runs.count

          assert_instance_of expected, try(act, who), [ state, act, who ].inspect
          assert_equal [ runs, state == :withdrawn ], [ EgressEntry.door_runs.count, @approval.reload.withdrawn? ], [ state, act, who ].inspect
        end
      end
    end
  end

  test "offers the withdrawal exactly while the runner accepts the approval, saying that what left stays out" do
    OUTCOMES.each_key do |state|
      in_state(state)
      row = row_of(@granted)
      accepted = Approval.active.exists?(@approval.id)

      assert_equal %i[ not_run failed failed_for_good ].include?(state), accepted, state
      assert_equal [ accepted ] * 2, [ row.css("form").any?, row.css("[data-undo-note]").any? ], state
      assert_equal [ state == :ok, state == :withdrawn ], [ row.css("[data-irreversible]").any?, row.css("[data-undone]").any? ], state
    end
    in_state(:failed)
    assert_equal "Vale para o que ainda não saiu: o que já foi enviado fica lá.", row_of(@granted).at_css("[data-undo-note]").text.squish
  end

  test "takes a failed send up under its own yes alone, never under another given to the same content" do
    in_state(:failed)
    try(:withdraw, :owner)
    again = acting_as(:owner) { Current.set(via: "ui") { Approval.grant(@drive, payload: @payload) } }

    assert_no_difference -> { EgressEntry.door_runs.count } do
      assert_equal WITHDRAWN, try(:retry, :owner).message
    end
    assert Approval.active.exists?(again.id)
  end

  # Withdrawing never waits for the agent, which cannot be called back: the run ends as it would.
  test "takes the owner's withdrawal during a run, which goes on, and nothing runs under the approval after it" do
    { owner: 10, relay: CONTENT.bytesize }.each do |who, size|
      approve
      answer(size:) do
        assert row_of(@granted).css("form").any?
        assert_equal [ GATE, FORBIDDEN, :done ], [ try(:withdraw, :agent).class, try(:withdraw, :unattended).class, try(:withdraw, who) ]
      end
      @attempt = run_the_door
      row = row_of(@granted)

      # Sent all the same, nothing says it was undone.
      sent = who == :relay
      assert_equal [ sent, sent, !sent ], [ @attempt.ok?, row.css("[data-irreversible]").any?, row.css("[data-undone]").any? ], who
      assert_equal REQUIRED, try(:fresh_run, who).message
      assert_equal WITHDRAWN, try(:retry, who).message unless sent
    end
  end

  test "refuses a new run or a retry while a run of the same content is under way, and never starts it afterwards" do
    %i[ fresh_run retry ].product(%i[ owner relay ]).each do |act, who|
      in_state(:failed)
      runs, attempts = EgressEntry.door_runs.count, Doors::Attempt.count
      answer(id: nil) { assert_match(/um envio deste conteúdo já está em andamento/, try(act, who).message) }

      assert_predicate run_the_door, :falhou?
      assert_equal [ runs + 1, attempts + 1 ], [ EgressEntry.door_runs.count, Doors::Attempt.count ], [ act, who ].inspect
      assert Approval.active.exists?(@approval.id)
    end
  end

  test "asks for the approval again once it holds the claim, should another run have ended well just before" do
    in_state(:not_run)
    just_before(Run::Lock, :hold_kind) { run_the_door }

    assert_equal SPENT, try(:fresh_run, :owner).message
    assert_equal 1, EgressEntry.door_runs.count
  end

  test "answers how the last run ended while nothing confirms what it wrote, one the agent never answered included" do
    { not_run: nil, ok: nil, failed: /ficou incompleto/, failed_for_good: /nada confirma/ }.each do |state, said|
      in_state(state)
      said ? assert_match(said, @approval.unsettled_run.attempt.message) : assert_nil(@approval.unsettled_run, state)
    end

    answer { raise Interrupt }
    assert_raises(Interrupt) { run_the_door }
    assert_equal [ EgressEntry.door_runs.last, nil ], [ @approval.unsettled_run, @approval.unsettled_run.attempt ]
    answer
    run_the_door
    assert_nil @approval.unsettled_run
  end

  test "asks for a new approval after a run that went well, and sends the same payload again under it" do
    in_state(:failed)
    assert_equal :done, try(:fresh_run, :owner)
    assert_equal SPENT, try(:retry, :owner).message, "the failed run's retry too: what it left was sent since"
    acting_as(:owner) { Approval.grant(@drive, via: "ui", payload: @payload) }

    assert_equal :done, try(:fresh_run, :owner)
    assert_equal SPENT, try(:fresh_run, :owner).message
  end

  private
    def in_state(state)
      approve
      case state
      when :failed, :withdrawn then answer(size: 10)
      when :failed_for_good then answer(id: nil)
      when :ok then answer
      end
      @attempt = run_the_door unless state == :not_run
      assert_equal :done, try(:withdraw, :owner) if state == :withdrawn
      answer
    end

    # Each approval stands alone: of another payload, with the earlier ones out of force.
    def approve
      Approval.update_all(withdrawn_at: Time.current)
      @payload = { "kind" => "drive_file", "title" => "Fornadas #{@sent += 1}", "content" => CONTENT }
      @approval = acting_as(:owner) { Approval.grant(@drive, via: "ui", payload: @payload) }
      @granted = @approval.events.sole
    end

    # What the agent answers, once the block has run: the moment a run is under way.
    def answer(id: "F1", size: CONTENT.bytesize, &during)
      document = JSON.generate({ "status" => "ok", "file" => { "id" => id, "size" => size, "text" => CONTENT }.compact })
      out = JSON.generate({ "type" => "result", "subtype" => "success", "session_id" => SecureRandom.uuid, "is_error" => false, "permission_denials" => [], "result" => document })
      @harness_machine.answer = lambda do |_call|
        during&.call
        FakeHarnessMachine::Result.new(ok: true, out:, code: 0, timed_out: false)
      end
    end

    def run_the_door
      acting_as(:owner) { Doors::AgentRun.call("drive", payload: @payload) }
    end

    # Done, or the refusal.
    def try(act, who)
      acting_as(who) do
        Current.set(quote: ("ok" if who == :relay)) do
          case act
          when :withdraw then Event.undo_together([ @granted ], **provenance_of(who))
          when :retry then @attempt.retry(payload: @payload, **provenance_of(who))
          when :fresh_run then Doors::AgentRun.call("drive", payload: @payload, **provenance_of(who))
          end
        end
      end
      :done
    rescue Brain::Error => refusal
      refusal
    end

    def row_of(event)
      get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
      css_select("tr##{ActionView::RecordIdentifier.dom_id(event)}").sole
    end
end
