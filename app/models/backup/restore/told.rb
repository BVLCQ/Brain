# The last restore as the Backup page tells it: its steps while it runs, how it ended in the words Saúde has, beside the copy it
# was of when nothing changed, what stayed closed, and the Brains there are to go back to.
class Backup::Restore::Told
  attr_reader :state

  def initialize(state = Backup::Restore.job.read)
    @state = state
  end

  # Whether it was of an import (FromImport), which has a page of its own; and the Brain that one took the place of, while it is kept.
  def import? = state&.dig("plan", "import").present?
  def kept_by_this = (kept.find { it.name == "kept-#{state["id"]}" } if state["status"] == "succeeded")

  def available? = Backup::Restore.availability.call
  def running? = state.present? && Backup::Restore.under_way?
  # How long after it ended the page still waits for it to be told: two of the five-minute looks that do it.
  TOLD_BY = 10.minutes

  # It ended, and what it came to is not told yet, some seconds later (Outcome.settle): its packages come only then. Judged of the state this page
  # read: the job's file may have come since.
  def being_told?
    state&.dig("finished_at").present? && !running? && Backup::Restore.unsettled? && Time.iso8601(state["finished_at"]).after?(TOLD_BY.ago)
  end
  # With its record lost or unreadable there is no step to show, and the Brains to go back to are there all the same.
  def steps = Brain::Updater::Restore::Job::STEPS.map { [ it, state.to_h.dig("steps", it, "state") || "pending" ] }
  # It is waiting for a file of his on its way into Brain, or back: before it prepares anything (Preparation), or before it stops
  # Brain (Switcher).
  def waiting_for_a_move?
    states = steps.to_h
    running? && (states["check"] == "running" || states.values_at("migrate", "stop") == %w[ done pending ]) && Brain::Updater::Restore::Moves.new(Backup::Restore.data_dir).under_way?
  end

  def at = state.dig("plan", "at")

  # Saúde's own finding on it (Health::Checks.restore): level and cause, or nil once there is nothing to say.
  def finding
    @finding ||= Health::Checks.restore if state && !running?
  end

  # The copy one that did not go on was of, which stays in the list with why; nil when it is told at the top.
  def refused_copy
    state.dig("plan", "copy") if finding&.reason.to_s == "failed"
  end

  def kept = @kept ||= Backup::Restore.kept
  # Whether its name is one the engine gave, which is all that is asked before he presses (Backup::Restore::LettingGo::Proof).
  def may_go?(kept) = kept.name.match?(Backup::Restore::LettingGo::KEPT)
  # What one he let go left on the disk, in Saúde's words, or nil.
  def left = @left ||= Health::Checks.kept
  # The space a kept Brain takes, which only he lets go.
  def size_of(kept) = kept.folder.find.sum { it.lstat.file? ? it.lstat.size : 0 }
  def set = Array(Backup::Restore::Closing.told["kept"]).index_with(nil)
  # The copy's packages that came, and those that did not, by the event that told it, for as long as what is off is said.
  def packages
    @packages ||= Event.where(action: "restore_applied").order(:id).last.then { it&.created_at&.after?(Backup::Restore::Closing::TOLD_FOR.ago) ? it.particulars.slice("packages", "packages_left", "packages_failed") : {} }
  end
  def closed = @closed ||= Backup::Restore::Closing.standing
end
