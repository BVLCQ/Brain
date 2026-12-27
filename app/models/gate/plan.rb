# What a gated act does beyond its params, for one with no plan class of its own (Task::Merge, Person::Merge…): the lines
# the dialog shows (Gate::Line), and what else the ticket binds of the record it acts on (`rests_on`, a goal's whole
# state). The lines are bound as they are read, each value whole, so a title that changed while the dialog was open opens
# it again (ADR-0003, #102).
#
# A door's has also where it goes (`destination`, which the gate binds apart), what he has to know first (`warning`), and why it
# cannot leave now, in words (`trouble`), which is said before he is asked for a yes.
Gate::Plan = Data.define(:lines, :rests_on, :destination, :warning, :trouble) do
  def initialize(lines:, rests_on: nil, destination: nil, warning: nil, trouble: nil)
    super
  end

  # What the ticket binds of it.
  def to_h = { lines:, rests_on: }
end
