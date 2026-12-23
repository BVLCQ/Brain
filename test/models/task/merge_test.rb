require "test_helper"

# A merge settles the proposals its plan lists, each the way it says, and no other (#102). The plan and the sweep share
# one rule (Proposal::Sweepable), and this compares what the one says with what the other does, over random proposals.
class Task::MergeTest < ActiveSupport::TestCase
  include TaskTestHelper

  AGENT = { prov: "observado", source: "SRC-0001" }.freeze
  ROUNDS = 60
  # A decider that says yes to any pair.
  YES = Class.new do
    def available? = true
    def same_task?(*) = Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "a mesma", provider: "hindsight", model: "demo")
  end.new

  # The duplicate, the one that stays, a task the duplicate blocks (its blocker moves) and one apart.
  setup do
    @dup, @keep, @blocked, @apart = tasks(:das), tasks(:forno), tasks(:centeio), tasks(:cardapio)
    acting_as(:owner) { @blocked.add_blocker(@dup) }
  end

  { owner: ->(dup, keep) { dup.merge(into: keep) }, relay: ->(dup, keep) { dup.merge(into: keep) },
    agent: ->(dup, keep) { dup.merge_or_propose(into: keep, decider: YES, **AGENT) } }.each do |voice, merge|
    test "settles what its plan lists, as it says, and nothing else, when the merge is the #{voice}'s" do
      seen = Hash.new(0)

      ROUNDS.times do |seed|
        ApplicationRecord.transaction(requires_new: true) do
          random = Random.new(seed)
          # An earlier firm date than the other's goes with the merge.
          acting_as(:owner) { Task.find(@dup.id).set_due("2026-12-15") } if random.rand < 0.5
          random_proposals random
          open = Proposal.pending.pluck(:code)

          acting_as(voice) do
            listed = @dup.reload.merge_plan(into: @keep.reload).settles.to_h { [ it[:code], it[:ends] == :rejected ? "rejeitada" : "aceita" ] }
            instance_exec(@dup, @keep, &merge)
            settled = Proposal.where(code: open).where.not(status: "aberta").pluck(:code, :status).to_h

            assert @dup.reload.merged?
            assert_equal settled, listed, "seed #{seed}"
            settled.each_key { |code| seen[Proposal.find_by!(code:).then { [ it.kind, it.target.code, it.status ] }] += 1 }
          end
          raise ActiveRecord::Rollback
        end
      end

      assert_operator seen.size, :>=, 6, "the rounds reach too few cases: #{seen}"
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
          assert_equal [ ends ].compact, dup.merge_plan(into: keep).settles.map { it[:ends] }, [ leaving, proposed ].inspect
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

  private
    # Up to eight, of every kind, about any of the four, some touched by the owner since and reopened by him: those the
    # next event on their task settles again.
    def random_proposals(random)
      tasks = [ @dup, @keep, @blocked, @apart ]

      random.rand(1..8).times do |index|
        kind, target, into = Proposal::KINDS.without("framework").sample(random:), *tasks.sample(2, random:)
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
