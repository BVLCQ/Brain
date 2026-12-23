# What accepting a proposal does, worked out before anything is written (Proposal::Acceptable#acceptance_plan): its effect
# in the owner's words, and, for one that merges two tasks, the merge's own plan (Task::Merge). `lines` is what the gate
# shows and `to_h` what the owner's ticket binds (ADR-0003, #102), wherever he accepts it: the open item, the dialog or a
# batch.
Proposal::Acceptance = Data.define(:effect, :merge) do
  def lines = [ effect, *merge&.lines ]
  def settles = merge ? merge.settles.pluck(:code) : []
  def to_h = { effect:, merge: merge&.to_h }
end
