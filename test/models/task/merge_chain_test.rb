require "test_helper"

# Merges that lean on each other (P3-16d): A into B and B into C, the duplicate reopened or closed in between, the same pair merged
# twice. Whatever the order, what Desfazer offers it does, what it refuses it says how to reach, and no part of a task is lost.
class Task::MergeChainTest < ActiveSupport::TestCase
  setup do
    # TASK-0908 has people and a due date and is in TASK-0902's way; TASK-0901 has neither, and a link.
    @first, @middle, @last = tasks(:cardapio), tasks(:forno), tasks(:das)
    acting_as(:owner) do
      tasks(:forno_novo).add_blocker(@first)
      @middle.edit(link: "https://exemplo.test/forno")
    end
    @floor = Event.maximum(:id)
    @before = whole
  end

  test "undoes the first merge of a chain once the second is undone, and gives every part back" do
    one, two = merge(@first, @middle), merge(@middle, @last)
    chained = whole
    assert_equal [ %w[ heitor-demo marina-demo voce ], %w[ TASK-0902 ], "https://exemplo.test/forno" ],
      [ @last.people.map(&:slug).sort, @last.unblocks.map(&:code), @last.link ], "the chain carried it all to the last"

    assert_equal [ nil, :undoable ], [ one.undo_state, two.undo_state ]
    assert_equal :superseded, refusal_of(one).key
    assert_equal chained, whole

    undo two
    assert_equal :undoable, one.undo_state
    undo one
    assert_equal @before, whole
  end

  test "undoes the two merges of a chain together, whichever is named first" do
    one, two = merge(@first, @middle), merge(@middle, @last)

    acting_as(:owner) { Event.undo_together([ one, two ].shuffle(random: Random.new(1))) }
    assert_equal @before, whole
  end

  test "undoes a chain whose middle task was reopened or closed in between, one change at a time, the newest first" do
    { reopen: ->(task) { task.reopen }, reopen_and_close: ->(task) { task.reopen; task.close(how: "feito") } }.each do |name, between|
      one, two = merge(@first, @middle), merge(@middle, @last)
      acting_as(:owner) { between.(@middle.reload) }

      refusal = refusal_of(two)
      assert_equal [ :pair_changed, "TASK-0901" ], [ refusal.key, refusal.record ], name
      assert_equal (name == :reopen ? %w[ task_reopened ] : %w[ task_closed task_reopened ]), refusal.changes.map(&:action), name
      assert_equal :superseded, refusal_of(one).key, name

      [ *refusal.changes, two, one ].each { undo it }
      assert_equal @before, whole, name
    end
  end

  # Reabrir on the duplicate, and then a merge into a third: nothing is lost for good.
  test "says what stands between a merge and its undo, a third task included, and undoes it once that is taken back" do
    one = merge(@first, @middle)
    acting_as(:owner) { @first.reload.reopen(reason: "não era a mesma") }
    reopened = @first.events.where(action: "task_reopened").sole
    assert_nil one.undo_state, "Desfazer is not offered where it would refuse"
    assert_equal [ reopened ], refusal_of(one).changes

    two = merge(@first, @last)
    refusal = refusal_of(one)
    assert_equal [ :pair_changed, "TASK-0908", [ two, reopened ] ], [ refusal.key, refusal.record, refusal.changes ]

    undo two
    assert_equal [ reopened ], refusal_of(one).changes
    undo reopened
    assert_equal :undoable, one.undo_state
    undo one
    assert_equal @before, whole
  end

  test "names three changes at most, and says how many more" do
    one = merge(@first, @middle)
    acting_as(:owner) { @first.reload.reopen }
    acting_as(:owner) { %w[ Um Dois Três Quatro ].each { |title| @first.edit(title:) } }

    refusal = refusal_of(one)
    assert_equal [ 3, 2 ], [ refusal.changes.size, refusal.more ]
    assert_match(/, e mais 2\. Nada mudou/, refusal.message)
  end

  # The second merge brought nothing new, so taking the pair apart by its record would leave the people and the block behind.
  test "undoes each merge of a pair merged twice by what that merge wrote" do
    one = merge(@first, @middle)
    acting_as(:owner) { @first.reload.reopen }
    reopened = @first.events.where(action: "task_reopened").sole
    two = merge(@first, @middle)
    assert_empty two.particulars["people"]

    [ two, reopened, one ].each { undo it }
    assert_equal @before, whole
  end

  test "merges again as he had, his title and his reason included, when the undo of a merge is undone" do
    one = merge(@first, @middle, title: "Forno e cardápio", reason: "são a mesma conversa")
    merged = whole
    apart = undo(one).find { it.action.task_unmerged? }

    undo apart
    assert_equal merged, whole
  end

  test "does not merge again over what he did to the duplicate since the merge was undone" do
    apart = undo(merge(@first, @middle)).find { it.action.task_unmerged? }
    assert_equal :undoable, apart.undo_state
    acting_as(:owner) { @first.reload.edit(title: "Cardápio de Natal e de Ano-Novo") }

    assert_nil apart.undo_state
    assert_equal %w[ task_updated ], refusal_of(apart).changes.map(&:action)
    undo @first.events.where(action: "task_updated").sole
    assert_equal :undoable, apart.undo_state
  end

  # The undo of the second merge takes the task back past the reopening and the drop he made in between, so they stand in no one's way.
  test "keeps the first merge's Desfazer past his own drop of the middle task" do
    one, two = merge(@first, @middle), merge(@middle, @last)
    acting_as(:owner) { @middle.reload.reopen }
    acting_as(:owner) { @middle.drop(reason: "é a mesma", duplicate_of: @last) }

    undo two
    assert_equal :undoable, one.undo_state
    undo one
    assert_equal @before.map { it.except("status") }, whole.map { it.except("status") }
  end

  # The notes on the task it blocks point at the undo they were written by, and outlive it.
  test "keeps an earlier change under a merge that was undone and made again, notes on a blocked task and all" do
    acting_as(:owner) { @middle.reload.edit(priority: "baixa") }
    edited = @middle.events.where(action: "task_updated").order(:id).last
    one = merge(@first, @middle)
    apart = undo(one).find { it.action.task_unmerged? }
    assert_equal :undoable, edited.undo_state
    again = undo(apart).find { it.action.task_merged? }

    assert Event.standing?(one.id), "the merge stands again"
    assert_nil edited.undo_state
    undo again
    undo edited
    assert_equal @before, whole
  end

  # Nothing names the reopening the first undo left on the duplicate: the redo's own drop, there too, is what takes the task past it.
  test "offers nothing older of a duplicate whose merge was undone and made again" do
    acting_as(:owner) { @first.reload.edit(title: "Cardápio de Natal") }
    edited = @first.events.where(action: "task_updated").order(:id).last
    one = merge(@first, @middle)
    assert_equal :superseded, refusal_of(edited).key
    2.times do
      apart = undo(one).find { it.action.task_unmerged? }
      assert_equal :undoable, edited.undo_state, "the merge is undone"
      one = undo(apart).find { it.action.task_merged? }

      assert_nil edited.undo_state, "the merge stands again"
      assert_equal :superseded, refusal_of(edited).key
    end

    undo one
    undo edited
    assert_equal @before, whole
  end

  test "undoes the second merge of a chain, makes it again, and still refuses the first" do
    one, two = merge(@first, @middle), merge(@middle, @last)
    chained = whole
    two = undo(undo(two).find { it.action.task_unmerged? }).find { it.action.task_merged? }

    assert_nil one.undo_state
    assert_equal :superseded, refusal_of(one).key
    assert_equal chained, whole

    [ two, one ].each { undo it }
    assert_equal [ @before, %w[ TASK-0903 TASK-0908 ] ], [ whole, tasks(:forno_novo).blocked_by.reload.map(&:code).sort ], "TASK-0902 waits for one of them, not for both"
  end

  test "keeps the owner's word on who merged what, in a pair taken apart one merge after the other" do
    one = merge(@first, @middle)
    acting_as(:owner) { @first.reload.reopen }
    reopened = @first.events.where(action: "task_reopened").sole
    two = merge(@first, @middle)
    undone = [ two, reopened, one ].map { undo(it) }.values_at(0, 2).map { |events| events.find { it.action.task_unmerged? } }

    history = Task::MergeHistory.of(@middle)
    assert_equal [ two, one ], undone.map { history.undone_by(it) }
    assert_not history.standing?(one)
    assert_nil history.last_standing
  end

  private
    def merge(duplicate, into, **) = acting_as(:owner) { duplicate.reload.merge(into: into.reload, **) }.then { into.events.where(action: "task_merged").order(:id).last }
    def undo(event) = acting_as(:owner) { event.reload.undo }

    def refusal_of(event)
      count = Event.count
      refusal = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { event.reload.undo } }
      assert_equal count, Event.count
      refusal
    end

    def whole
      [ @first, @middle, @last, tasks(:forno_novo) ].map do |task|
        task.reload.attributes.except("updated_at").merge("people" => task.people.reload.map(&:slug).sort, "blocked_by" => task.blocked_by.reload.map(&:code).sort,
          "unblocks" => task.unblocks.reload.map(&:code).sort, "notes" => task.notes.reload.reject { it.author == "system" }.map(&:body).sort)
      end
    end
end
