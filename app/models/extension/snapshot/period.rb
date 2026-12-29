# From one day to another, both in it: Brain 2's `share period`. Its days are typed, so the form offers none.
class Extension::Snapshot::Period < Extension::Snapshot::Span
  def self.offered = nil

  def initialize(from, to) = super(Date.iso8601(from)..Date.iso8601(to))

  private
    def named_after = { from: day(@days.first), to: day(@days.last) }
end
