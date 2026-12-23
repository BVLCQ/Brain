# What accepting a proposal does, worked out before anything is written (Proposal::Acceptable#acceptance_plan): its effect
# in the owner's words, the text it writes on the task (how it closed, why it was dropped), for one that merges two tasks
# the merge's own plan (Task::Merge), and the other open proposals it settles (Proposal::Settlement). `lines` is what the
# gate shows and `to_h` what the owner's ticket binds (ADR-0003, #102), wherever he accepts it: the open item, the dialog or
# a batch.
Proposal::Acceptance = Data.define(:effect, :merge, :settlements, :how, :reason) do
  def initialize(effect:, merge: nil, settlements: [], how: nil, reason: nil)
    super(effect:, merge:, settlements: merge ? merge.settles : settlements, how:, reason:)
  end

  def lines
    [ effect, (words(:how, how:) if how), (words(:reason, reason:) if reason), *(merge ? merge.lines : settlements.map(&:line)) ].compact
  end

  def settles = settlements.map(&:code)

  private
    def words(key, **values) = Gate::Line.say("proposals.acceptances.create.preview.#{key}", **values)
end
