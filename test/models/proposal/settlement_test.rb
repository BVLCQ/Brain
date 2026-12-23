require "test_helper"

# An act on a task settles the open proposals its gate lists, each the way it says, and no other (#102). The plans and the
# sweep share one rule (Proposal::Sweepable), and this compares what the one says with what the other does, over random
# proposals, for each gated act that sweeps.
class Proposal::SettlementTest < ActiveSupport::TestCase
  include TaskTestHelper

  AGENT = { prov: "observado", source: "SRC-0001" }.freeze
  ROUNDS = 20
  # A decider that says yes to any pair.
  YES = Class.new do
    def available? = true
    def same_task?(*) = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "hindsight", model: "demo")
  end.new

  # The duplicate, the one that stays, a task the duplicate blocks (its blocker moves), one apart and one closed.
  setup do
    @dup, @keep, @blocked, @apart, @closed = tasks(:das), tasks(:forno), tasks(:centeio), tasks(:cardapio), Task.find_by_code!("TASK-0906")
    # The duplicate's effort is his; who set its block is said by each round.
    acting_as(:owner) { @dup.edit(effort: "1h") }
  end

  # [ who acts, what the plan lists, the act, the least cases the rounds must reach ]
  #
  # Since #70 an update proposal is settled only by what ends its task, so an act that leaves the task open settles no
  # update: its rounds reach no case, and the check is that the plan and the sweep agree on that. What he did to another
  # matter is no answer to a proposal he has not read.
  ACTS = {
    "the owner's merge" => [ :owner, -> { @dup.merge_plan(into: @keep).settles }, -> { @dup.merge(into: @keep) }, 6 ],
    "a relayed merge" => [ :relay, -> { @dup.merge_plan(into: @keep).settles }, -> { @dup.merge(into: @keep) }, 6 ],
    # An agent's preview shows only what the owner's yes would do; the plan here is read as the owner reads it, since the
    # agent's own merge does drop the duplicate, and the sweep must say so.
    "an agent's merge on the decider's yes" => [ :agent, -> { @dup.merge_plan(into: @keep, by_owner: true).settles }, -> { @dup.merge_or_propose(into: @keep, decider: YES, **AGENT) }, 6 ],
    "a drop" => [ :owner, -> { @dup.settled_by_dropping }, -> { @dup.drop(reason: "não precisa") }, 2 ],
    "a drop as a duplicate" => [ :owner, -> { @dup.settled_by_dropping(duplicate_of: @keep) }, -> { @dup.drop(reason: "repetida", duplicate_of: @keep) }, 2 ],
    "a reopening" => [ :owner, -> { @closed.settled_by_touching }, -> { @closed.reopen(reason: "voltou") }, 0 ],
    "a pair judged different" => [ :owner, -> { @dup.settled_by_touching }, -> { @dup.not_duplicate(@keep, reason: "são duas") }, 0 ],
    "an agent's pair judged different" => [ :agent, -> { @dup.settled_by_touching }, -> { @dup.not_duplicate(@keep, reason: "são duas", **AGENT) }, 0 ],
    "an accepted closing" => [ :owner, -> { @asked[:close].acceptance_plan.settlements }, -> { @asked[:close].accept }, 2 ],
    "an accepted drop" => [ :owner, -> { @asked[:drop].acceptance_plan.settlements }, -> { @asked[:drop].accept }, 2 ],
    "an accepted reestimate" => [ :owner, -> { @asked[:effort].acceptance_plan(effort: "3h").settlements }, -> { @asked[:effort].accept(effort: "3h") }, 0 ],
    "a reestimate to the effort it has" => [ :owner, -> { @asked[:effort].acceptance_plan(effort: "1h").settlements }, -> { @asked[:effort].accept(effort: "1h") }, 0 ],
    "an accepted date" => [ :owner, -> { @asked[:date].acceptance_plan.settlements }, -> { @asked[:date].accept }, 1 ],
    "an accepted record" => [ :owner, -> { @asked[:record].acceptance_plan.settlements }, -> { @asked[:record].accept }, 0 ]
  }.freeze

  ACTS.each do |name, (voice, plan, act, least)|
    test "settles what its plan lists, as it says, and nothing else: #{name}" do
      seen = Set.new

      ROUNDS.times do |seed|
        ApplicationRecord.transaction(requires_new: true) do
          # The last round's rollback took back the rows, not what these hold.
          [ @dup, @keep, @blocked, @apart, @closed ].each(&:reload)
          random = Random.new(seed)
          # An earlier firm date than the other's goes with the merge, and two firm dates that differ are the owner's to
          # settle (#70): so an agent's round clears the other's instead, or its merge would only ever be proposed.
          if random.rand < 0.5
            voice == :agent ? acting_as(:owner) { Task.find(@keep.id).clear_due } : acting_as(:owner) { Task.find(@dup.id).set_due("2026-12-15") }
          end
          # The duplicate is on `watching`, and a pair with a task there is the owner's to settle (#70): in an agent's round
          # he took it off, as he would before he asked for a merge.
          acting_as(:owner) { Task.find(@dup.id).revise({ list: "waiting", owner: "sonia-demo" }) } if voice == :agent
          # A blocker the owner set is his word, which an agent's merge may not move (#70): so it is his in his rounds
          # and the agent's in an agent's, that its merge may move it.
          acting_as(voice == :agent ? :agent : :owner) { Task.find(@blocked.id).add_blocker(@dup, **(voice == :agent ? AGENT : {})) }
          # A drop of the duplicate as a duplicate of the one that stays, which a merge and a drop settle.
          acting_as(:agent) { Proposal.propose(kind: "descartar-acao", summary: "É repetida", target: @dup, into: @keep, **AGENT) }
          random_proposals random
          propose_the_accepted(name)
          open = Proposal.pending.pluck(:code) - @asked.values.compact.map(&:code)

          acting_as(voice) do
            [ @dup, @keep, @closed ].each(&:reload)
            listed = instance_exec(&plan).to_h { [ it.code, it.ends == :rejected ? "rejeitada" : "aceita" ] }
            # A pair that is the owner's to settle is held for him (#70): a task on `watching`, a date that differs, what he
            # said of the pair. Nothing is merged, and so nothing is settled.
            held = voice == :agent && Task::PairRuling.new(@dup, @keep).left_to_owner
            listed = {} if held
            instance_exec(&act)
            assert_not_predicate @dup.reload, :merged?, "a held pair is not merged" if held
            settled = Proposal.where(code: open).where.not(status: "aberta").pluck(:code, :status).to_h

            assert_equal settled, listed, "seed #{seed}"
            settled.each_key { |code| seen << Proposal.find_by!(code:).then { [ it.kind, it.target.code, it.status ] } }
          end
          raise ActiveRecord::Rollback
        end
      end

      if least.zero? then assert_empty seen, "an act that leaves the task open settles no update (D-11)"
      else assert_operator seen.size, :>=, least, "the rounds reach too few cases: #{seen}"
      end
    end
  end

  # #69: a date an agent proposed waits through a merge that leaves the date as it was, and ends by the date the merge gives.
  test "says of a proposed date how the merge ends it: made, refused, or left waiting" do
    [ [ "2026-12-15", "2026-12-15", :made, "aceita" ], [ "2026-12-15", "2026-12-21", :rejected, "rejeitada" ],
      [ nil, "2026-12-21", nil, "aberta" ], [ "2026-12-19", "2026-12-21", nil, "aberta" ] ].each do |leaving, proposed, ends, status|
      ApplicationRecord.transaction(requires_new: true) do
        dup, keep = [ @dup, @keep ].map { Task.find(it.id) }
        acting_as(:owner) { dup.set_due(leaving) } if leaving
        acting_as(:agent) { keep.suggest_due(proposed, reason: "a lenha chega", **AGENT) }
        proposal = keep.due_proposals.sole

        acting_as(:owner) do
          assert_equal [ ends ].compact, dup.merge_plan(into: keep).settles.map(&:ends), [ leaving, proposed ].inspect
          dup.merge(into: keep)
        end
        assert_equal status, proposal.reload.status, [ leaving, proposed ].inspect
        raise ActiveRecord::Rollback
      end
    end
  end

  test "keeps from coming back a suggestion the owner's merge replaced, until he undoes the merge" do
    dup, keep = tasks(:forno), tasks(:orcamento_forno)
    again = -> { acting_as(:agent) { Task.find(keep.id).suggest_due("2026-12-16", reason: "Caio-demo prometeu o orçamento na reunião de 10/12", **AGENT) } }
    acting_as(:owner) { dup.merge(into: keep) }
    assert_equal [ Date.new(2026, 12, 18), false ], [ keep.reload.due_on, keep.due_suggested ]
    assert_raises(Brain::Error::Validation, &again)

    acting_as(:owner) { dup.reload.unmerge }
    acting_as(:agent) { Task.find(keep.id).clear_due(**AGENT) }
    again.()
    assert_equal [ Date.new(2026, 12, 16), true ], [ keep.reload.due_on, keep.due_suggested ]
  end

  test "lists nothing for a date the task has already" do
    acting_as(:owner) { @dup.set_due("2026-12-21") }
    first, second = [ "a festa", "a feira" ].map do |why|
      acting_as(:agent) { Proposal.propose(kind: "mudar-prazo", summary: "Mudar o prazo", target: @dup, due_on: Date.new(2026, 12, 21), evidence: why, **AGENT) }
    end

    acting_as(:owner) do
      assert_empty first.acceptance_plan.settles
      first.accept
    end
    assert second.reload.pending?
  end

  # Closing writes a note on each open task it blocked, which sweeps that one's proposals too. Since #70 that settles only
  # what ends the matter: a note about another task is no answer to an update he has not read, so the update waits.
  test "settles nothing on a task it blocks by the note it writes there" do
    waiting = acting_as(:agent) { Proposal.propose(kind: "atualizar-acao", summary: "Mudar a farinha", target: @blocked, **AGENT) }
    propose_the_accepted("an accepted closing")

    acting_as(:owner) do
      assert_empty @asked[:close].acceptance_plan.settles
      @asked[:close].accept
    end
    assert_predicate waiting.reload, :pending?
  end

  test "settles nothing on a task it blocks that stays open, for an update or a close" do
    [ "atualizar-acao", "fechar-acao" ].each do |kind|
      ApplicationRecord.transaction(requires_new: true) do
        [ @dup, @blocked ].each(&:reload)
        waiting = acting_as(:agent) { Proposal.propose(kind:, summary: "Sobre a do centeio", target: @blocked, **AGENT) }
        propose_the_accepted("an accepted closing")

        acting_as(:owner) do
          assert_empty @asked[:close].acceptance_plan.settles, kind
          @asked[:close].accept
        end
        assert_predicate waiting.reload, :pending?, kind
        assert_predicate @blocked.reload, :open?
        raise ActiveRecord::Rollback
      end
    end
  end

  private
    # The proposal the act accepts, of its kind, beside the random ones.
    def propose_the_accepted(name)
      kind = { "an accepted closing" => "fechar-acao", "an accepted drop" => "descartar-acao", "an accepted reestimate" => "reestimar",
        "a reestimate to the effort it has" => "reestimar", "an accepted record" => "atualizar-acao", "an accepted date" => "mudar-prazo" }[name]
      @asked = {}
      return unless kind

      into = @blocked if kind == "descartar-acao"
      Proposal.pending.where(kind: Proposal::DUPLICATE_KINDS, target: [ @dup, @blocked ], into: [ @dup, @blocked ]).each(&:destroy!) if into
      key = { "fechar-acao" => :close, "descartar-acao" => :drop, "reestimar" => :effort, "atualizar-acao" => :record, "mudar-prazo" => :date }.fetch(kind)
      @asked[key] = acting_as(:agent) { Proposal.propose(kind:, summary: "A que ele aceita", target: @dup, into:, due_on: (Date.new(2026, 12, 21) if key == :date), evidence: "só desta", **AGENT) }
    end

    # Six to ten, of every kind but mostly those a sweep settles, about any of the five but mostly those the acts are
    # on, some touched by the owner since and reopened by him: those the next event on their task settles again.
    def random_proposals(random)
      tasks = [ @dup, @keep, @blocked, @apart, @closed ]

      random.rand(6..10).times do |index|
        kind, target = [ *Proposal::KINDS.without("framework"), *Proposal::SWEPT_KINDS, "atualizar-acao" ].sample(random:), [ *tasks, @dup, @dup, @keep, @closed ].sample(random:)
        into = tasks.without(target).sample(random:)
        into = nil unless kind.in?(Proposal::DUPLICATE_KINDS)
        due_on = %w[ 2026-12-15 2026-12-18 2026-12-21 ].sample(random:).to_date if kind == "mudar-prazo"
        proposal = acting_as(:agent) { Proposal.propose(kind:, summary: "Proposta #{index}", target:, into:, due_on:, **AGENT) }

        if random.rand < 0.4
          acting_as(:owner) do
            Task.find(target.id).then { kind == "mudar-prazo" ? it.set_due("2026-12-20") : it.add_note("Vi.") }
            proposal.reload.reopen(reason: "ainda vale") unless proposal.reload.pending?
          end
        end
      rescue Brain::Error::Validation
        next # a pair already proposed
      end
    end
end
