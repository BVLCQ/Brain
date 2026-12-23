# What is not in the databases and still decides what runs (ADR-0025 item 28), written from the rows of the Brain that is live once
# the restore is told, there and back, and never before: until then the switch may still go back, and these files have to be right
# for the Brain it would go back to.
#
# - Each agent's allow rules (Harness::RulesFile): one the Brain that left granted and this one did not is set aside, and comes back
#   with the Brain that did. One he took back is in no file, so no copy brings it back.
# - The native extensions' boot file (Extension::Natives.follow_rows), which the program that switched left empty.
module Backup::Restore::Beside
  def self.follow(state)
    leaving = Backup::Restore::Closing.the_one_that_left(state)
    granted, known = [ Backup::Restore::Side.live, leaving ].map { |side| rules_of(side) if side }
    (granted.keys | known.to_h.keys).each do |slug|
      Harness::RulesFile.new(slug:, home: Harness.machine.home).follow(granted: granted.fetch(slug, []), known: known&.fetch(slug, []))
    rescue Harness::Refused => refused
      # A file Brain does not write, it does not run with either.
      Rails.error.report(refused, handled: true)
    end
    begin
      Extension::Natives.follow_rows(state["id"])
    rescue SystemCallError => error
      # The switch left nothing on in it, so nothing native runs, and the next start says so in the rows (Extension::Natives.sync_now).
      # A restore never told would refuse the way back.
      Rails.error.report(error, handled: true)
    end
  end

  def self.rules_of(side)
    side.openings.keys.filter_map { it.delete_prefix("rule:").split("/", 2) if it.start_with?("rule:") }.group_by(&:first).transform_values { |of| of.map(&:last) }
  end
  private_class_method :rules_of
end
