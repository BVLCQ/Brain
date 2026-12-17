# A structural change worked out before it is made (D-04, P3-09): what the structural gate's dialog shows, and what the
# node then records, from the one piece of code, so the two never drift. `diff` is Brain 2's text the PlanChange keeps
# (`GOAL-1 editado · título: A → B`), nil while the change would change nothing; `lines` are what the dialog shows of it
# (the diff itself for a revision or a removal, the new node's fields for an addition, whose code is only given when it
# is made); `before` and `after` are the node's state on each side, which the event records and the gate binds.
class PlanChange::Draft < Data.define(:diff, :lines, :before, :after)
  def initialize(diff:, lines: [ diff ].compact, before: {}, after: {})
    super
  end

  def changed?
    lines.any?
  end
end
