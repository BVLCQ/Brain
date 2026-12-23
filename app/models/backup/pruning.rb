# Which old copies may go, by one rule (spec/06 §6, ADR-0025 item 7):
#
#   Brain deletes a copy only when every document in it that Brain should still have is either whole in Brain today, or in a
#   copy that stays and that was read back just now.
#
# A document Brain should still have is one whose row is in today's database, known by its bytes (the row's checksum and size),
# so one that moved folder is the same document; one the owner deleted holds nothing back. The newest `keep` stay in any case.
# The older ones are judged from the newest back, so of several with the same document the newest that reads back is the one
# that stays.
#
# Nothing is read twice for nothing: the copy just made was read back as it was made, and when it has every document, that is
# the whole answer. Other copies are read only for a document it does not have.
class Backup::Pruning
  # An old copy that stays, the documents it stays for (their rows' ids), and whether it was read back now.
  Spared = Data.define(:copy, :documents, :read)

  # `copies` is this Brain's own, `latest` first; `latest_read` says it was read back just now.
  def initialize(copies, keep:, source:, latest_read: false)
    @latest, @source, @latest_read = copies.first, source, latest_read
    @staying, @leaving = copies.take(keep), copies.drop(keep)
  end

  # The copies that may go, and the older ones that stay.
  def call
    wanted = wanted_today
    @staying.drop(1).each { |copy| wanted -= had_by(copy, wanted) if had_by(copy, wanted).any? && read_back?(copy) }

    spared = @leaving.filter_map do |copy|
      documents = had_by(copy, wanted)
      next if documents.empty?

      read = read_back?(copy)
      wanted -= documents if read
      Spared.new(copy:, documents: documents.map { it["id"] }, read:)
    end
    [ @leaving - spared.map(&:copy), spared ]
  end

  private
    # The documents an old copy has that are neither in the copy just made nor whole in Brain.
    def wanted_today
      return [] if @leaving.empty?

      documents = @source.documents
      documents -= had_by(@latest, documents) if read_back?(@latest)
      documents.select { |document| @leaving.any? { it.has?(document) } }.reject { @source.whole?(it) }
    end

    def had_by(copy, documents) = documents.select { copy.has?(it) }

    # One whose bytes a cloud took away is not read: that would bring all of it back.
    def read_back?(copy)
      return true if @latest_read && copy == @latest

      !copy.bytes_away? && copy.verify.present?
    rescue Backup::Refused, SystemCallError, SQLite3::Exception
      false
    end
end
