module Focus
  # A stretch of the owner's time for one task: its number in the plan, the task's code, when it starts and ends (moments, so a
  # change of the clock moves nothing), and whether he moved it himself. The plan keeps a list of them (ADR-0032 item 1).
  Block = Data.define(:number, :task, :starts_at, :ends_at, :moved) do
    def self.load(fields)
      new(number: fields["number"], task: fields["task"], starts_at: Time.iso8601(fields["starts_at"]), ends_at: Time.iso8601(fields["ends_at"]),
        moved: fields["moved"] == true)
    end

    def initialize(number:, task:, starts_at:, ends_at:, moved: false) = super

    def dump
      { "number" => number, "task" => task, "starts_at" => starts_at.utc.iso8601, "ends_at" => ends_at.utc.iso8601, "moved" => moved }
    end

    def minutes = ((ends_at - starts_at) / 60).to_i

    def overlaps?(from, to) = starts_at < to && ends_at > from
  end
end
