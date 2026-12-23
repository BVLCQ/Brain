# What accepting a proposal does, worked out before anything is written (Proposal::Acceptable#acceptance_plan): its effect
# in the owner's words, for one that merges two tasks the merge's own plan (Task::Merge), and the other open proposals it
# settles (Proposal::Settlement). `lines` is what the gate shows and `to_h` what the owner's ticket binds (ADR-0003, #102),
# wherever he accepts it: the open item, the dialog or a batch.
Proposal::Acceptance = Data.define(:effect, :merge, :settlements) do
  def initialize(effect:, merge: nil, settlements: [])
    super(effect:, merge:, settlements: merge ? merge.settles : settlements)
  end

  def lines = [ effect, *(merge ? merge.lines : settlements.map(&:line)) ]
  def settles = settlements.map(&:code)
end
