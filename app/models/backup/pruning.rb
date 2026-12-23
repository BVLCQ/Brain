# Which old copies may go, by one rule (spec/06 §6, ADR-0025 item 7):
#
#   Brain deletes a copy only when every document in it that Brain should still have is either whole in Brain today, or in a
#   copy that stays and that was read back just now.
#
# Of a document that is missing or changed in Brain today, that is asked twice: of the document as it came in, and of the last
# version any copy has of it, for one he edited by hand in Brain's folder and then lost.
#
# A document Brain should still have is one whose row is in today's database, known by its bytes (the row's checksum and size),
# so one that moved folder is the same document; one the owner deleted holds nothing back. Its last version is known by the row
# itself, whatever its bytes became. The newest `keep` stay in any case.
# The older ones are judged from the newest back, so of several with the same document the newest that reads back is the one
# that stays.
#
# A copy made before a restore (Backup::BEFORE_RESTORE) is outside the owner's number, so a restore he tried never pushes out one
# of his. Those of restores that went on are among the held; of the others the newest stays, and the older are judged as any.
#
# After a restore the database is older than some copies, and what is only in those has no row for the rule to see. So the
# copies newer than the Brain it put in place (`held`, Backup::Restore.held_copies) are not judged: they stay until the owner
# deletes them. Their rows are of another history, where the same id may be another document, so none of them ever answers for
# the last version of one.
#
# Nothing is read twice for nothing: the copy just made was read back as it was made, and when it has every document, that is
# the whole answer. Other copies are read only for a document it does not have.
class Backup::Pruning
  # An old copy that stays, what it stays for (rows' ids): the documents it has as they came in, and those it only has the last
  # version of; and whether it was read back now.
  Spared = Data.define(:copy, :documents, :versions, :read)

  # What is asked of the copies: a document as it came in, or, with `last`, whatever the newest copy that has it has.
  Wanted = Data.define(:document, :last) do
    def in?(copy) = last ? copy.version_of?(document) : copy.has?(document)
  end

  # `copies` is this Brain's own, `latest` first; `latest_read` says it was read back just now; `held`, by name, stay.
  def initialize(copies, keep:, source:, latest_read: false, held: [])
    @latest, @source, @latest_read, @held = copies.first, source, latest_read, held.to_set
    tries, counted = copies.partition { it.why == Backup::BEFORE_RESTORE && it != @latest }
    may_go = counted.drop(keep) + tries.reject { held?(it) }.drop(1)
    @leaving = copies.select { it.in?(may_go) && !held?(it) }
    @staying = copies - @leaving
  end

  # The copies that may go, and the older ones that stay.
  def call
    wanted = wanted_today
    @staying.drop(1).each { |copy| wanted -= had_by(copy, wanted) if had_by(copy, wanted).any? && read_back?(copy) }

    spared = @leaving.filter_map do |copy|
      held = had_by(copy, wanted)
      next if held.empty?

      read = read_back?(copy)
      wanted -= held if read
      versions, documents = held.partition(&:last).map { |part| part.map { it.document["id"] } }
      Spared.new(copy:, documents:, versions: versions - documents, read:)
    end
    [ @leaving - spared.map(&:copy), spared ]
  end

  private
    def held?(copy) = @held.include?(copy.name)

    # What an old copy has that is neither in the copy just made nor whole in Brain.
    def wanted_today
      return [] if @leaving.empty?

      made, documents = read_back?(@latest), @source.documents
      documents = documents.reject { @latest.has?(it) } if made
      documents = documents.select { |document| @leaving.any? { it.has?(document) || it.version_of?(document) } }.reject { @source.whole?(it) }

      wanted = documents.flat_map { |document| [ false, true ].map { |last| Wanted.new(document:, last:) } }
      made ? wanted - had_by(@latest, wanted) : wanted
    end

    def had_by(copy, wanted) = wanted.select { it.in?(copy) && !(it.last && held?(copy)) }

    # One whose bytes a cloud took away is not read: that would bring all of it back.
    def read_back?(copy)
      return true if @latest_read && copy == @latest

      !copy.bytes_away? && copy.verify.present?
    rescue Backup::Refused, SystemCallError, SQLite3::Exception
      false
    end
end
