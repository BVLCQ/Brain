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
# A declarative extension's package is held to the same: while the extension has a row and the copy just made is without its package,
# the newest copy that has it and reads back stays (issue #372). Nobody deletes a package from a copy by deleting a document, so
# those are never more than MOST_FOR_PACKAGES, the newest, and those that do not read back, counted apart, never more either. What the
# number leaves out goes only at the second backup: the first names it, and keeps the last copy that has it until the next (`warned`).
#
# Nothing is read twice for nothing: the copy just made was read back as it was made, and when it has every document, that is
# the whole answer. Other copies are read only for a document it does not have.
class Backup::Pruning
  MOST_FOR_PACKAGES = 3

  # An old copy that stays, what it stays for: the documents it has as they came in, and those it only has the last version of
  # (rows' ids), and the packages, by name; those it stays for only until the next backup; and whether it was read back now.
  Spared = Data.define(:copy, :documents, :versions, :packages, :last_call, :read) do
    def initialize(documents: [], versions: [], packages: [], last_call: [], **) = super
  end

  # What is asked of the copies: a document as it came in, or, with `last`, whatever the newest copy that has it has.
  Wanted = Data.define(:document, :last) do
    def in?(copy) = last ? copy.version_of?(document) : copy.has?(document)
  end

  Package = Data.define(:name) do
    def in?(copy) = copy.packages.to_a.include?(name)
  end

  # `copies` is this Brain's own, `latest` first; `latest_read` says it was read back just now; `held`, by name, stay;
  # `warned` are the packages the last backup said would go.
  def initialize(copies, keep:, source:, latest_read: false, held: [], warned: [])
    @warned = warned
    @latest, @source, @latest_read, @held = copies.first, source, latest_read, held.to_set
    tries, counted = copies.partition { it.why == Backup::BEFORE_RESTORE && it != @latest }
    may_go = counted.drop(keep) + tries.reject { held?(it) }.drop(1)
    @leaving = copies.select { it.in?(may_go) && !held?(it) }
    @staying = copies - @leaving
  end

  # The copies that may go, the older ones that stay, and the packages that go with the first, by name.
  def call
    wanted = wanted_today + packages_today
    @staying.drop(1).each { |copy| wanted -= had_by(copy, wanted) if had_by(copy, wanted).any? && read_back?(copy) }

    for_packages = Hash.new(0)
    spared = @leaving.filter_map do |copy|
      packages, held = had_by(copy, wanted).partition { it.is_a?(Package) }
      next if held.empty? && packages.empty?

      read = read_back?(copy)
      next if held.empty? && for_packages[read] == MOST_FOR_PACKAGES

      for_packages[read] += 1 if held.empty?
      wanted -= held + packages if read
      versions, documents = held.partition(&:last).map { |part| part.map { it.document["id"] } }
      Spared.new(copy:, documents:, versions: versions - documents, packages: packages.map(&:name), read:)
    end
    going = @leaving - spared.map(&:copy)
    last, lost = last_ones(wanted.grep(Package).map(&:name), going, damaged: spared.flat_map(&:packages))
    [ going - last.map(&:copy), spared + last, lost ]
  end

  private
    # Of the packages no copy that stays has whole, those said now, each with the copy that waits for the next backup, and those that were
    # said already. One that stays in a copy Brain could not read back (`damaged`) counts only when a sound copy goes.
    def last_ones(names, going, damaged:)
      copies = names.index_with { |name| going.select { Package.new(name).in?(it) }.then { |those| those.find { read_back?(it) } || (those.first unless name.in?(damaged)) } }.compact
      waiting = copies.except(*@warned).group_by(&:last).transform_values { |pairs| pairs.map(&:first) }
      [ waiting.map { |copy, last_call| Spared.new(copy:, last_call:, read: read_back?(copy)) }, copies.keys & @warned ]
    end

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

    # The packages of the extensions Brain has that the copy just made is without.
    def packages_today
      return [] if @leaving.none? { it.packages.present? }

      names = Extension.where(kind: "declarative").order(:name).pluck(:name)
      names -= @latest.packages.to_a if read_back?(@latest)
      names.map { Package.new(it) }
    end

    def had_by(copy, wanted) = wanted.select { it.in?(copy) && !(it.is_a?(Wanted) && it.last && held?(copy)) }

    # One whose bytes a cloud took away is not read: that would bring all of it back.
    def read_back?(copy)
      return true if @latest_read && copy == @latest

      (@read ||= {}).fetch(copy.name) { @read[copy.name] = reads?(copy) }
    end

    def reads?(copy)
      !copy.bytes_away? && copy.verify.present?
    rescue Backup::Refused, SystemCallError, SQLite3::Exception
      false
    end
end
