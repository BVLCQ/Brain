# What letting a kept Brain go takes away, worked out from it and from the Brain that runs, and written nowhere: what the gate
# shows and its ticket binds. Only the words are Backup::Restore::Plan's: what is lost is another question (Comparison).
class Backup::Restore::LettingGo::Plan < Backup::Restore::Plan
  # `until_when` it was his Brain is read before its folder leaves its name.
  attr_reader :proof, :until_when

  def self.of(kept:) = new(Backup::Restore::FromKept.find(kept))

  def initialize(origin)
    @proof = Backup::Restore::LettingGo::Proof.new(origin.folder)
    raise Backup::Restore::Refused, :kept_not_brains unless origin.name.match?(Backup::Restore::LettingGo::KEPT)

    proof.judge
    @until_when = origin.plan["at"]
    super
  end

  def id = origin.name.delete_prefix("kept-")

  def to_h
    { "kept" => origin.name, "seal" => proof.seal, "at" => until_when, "lines" => lines, "warning" => warning }
  end

  # What is lost with it, what was not compared, always, whether a copy of it is known, and what stays.
  def lines
    @lines ||= [ *lost, (say(:let_go_same) if comparison.equal? && !proof.unread_beside?), (say(:let_go_strange) if comparison.strange), say(:let_go_not_compared),
      (say(:let_go_copy, name: Gate::Line.id(safety.name)) if safety), say(:let_go_back), say(:let_go_stays) ].compact
  end

  # What he has to know first: that Brain cannot say all he loses, or that it knows of no other copy.
  def warning
    unknown = if !comparison.read? then say(:let_go_unread)
    elsif proof.unread_beside? then say(:let_go_partly)
    end
    [ unknown, (say(:let_go_no_copy) unless safety) ].compact.then { Gate::Line.join(it, " ") if it.any? }
  end

  # The copy made of it before the switch that set it aside, still in his folder: its list says it is whole, and each file of that
  # list is there. What is in them is not read here, and the gate says so.
  def safety
    return @safety if defined?(@safety)

    told = Event.where(action: "restore_applied").where("json_extract(particulars, '$.restore') = ?", id).last&.particulars.to_h["safety"]
    told ||= Backup::Restore.job.read.then { it.dig("plan", "safety") if it && it["id"] == id }
    @safety = (Backup::Shelf.new.find(told) if told).then { it if it&.own? && it.whole? && it.all_here? }
  rescue SystemCallError
    @safety = nil
  end

  def start(by:) = Backup::Restore::LettingGo.call(self, by:)

  private
    attr_reader :comparison

    # A Brain that does not read, or of another version, may still be let go: he is told what cannot be said.
    def look
      @comparison = Backup::Restore::LettingGo::Comparison.new(proof, counted:)
    end

    def lost
      parts = parts_of(comparison.gone.slice(*counted))
      groups = comparison.groups.sort.map { say("together_names.#{it}") }
      [ (say(:let_go_only, what: sentence(parts)) if parts.any?), (say(:let_go_together, what: sentence(groups)) if groups.any?),
        *{ let_go_changed: comparison.changed, let_go_history: comparison.history, let_go_files_gone: comparison.files_gone,
          let_go_files_changed: comparison.files_changed, let_go_files_unread: comparison.unread }.map { |line, count| say(line, count:) if count.positive? } ]
    end
end
