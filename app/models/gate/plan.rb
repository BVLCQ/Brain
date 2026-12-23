# What a gated act does beyond its params, for one with no plan class of its own (Task::Merge, Person::Merge…): the lines
# the dialog shows, and what else the ticket binds of the record it acts on (`rests_on`, a goal's whole state). The lines
# are bound as they are read, so a title that changed while the dialog was open opens it again (ADR-0003, #102).
Gate::Plan = Data.define(:lines, :rests_on) do
  def initialize(lines:, rests_on: nil)
    super
  end
end
