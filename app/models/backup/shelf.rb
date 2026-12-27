# The copies in the owner's folder (spec/06 §6): what the page lists, and what Brain may take away. The folder is the truth:
# a copy the owner deleted is gone, and one another computer put there is shown and never touched.
class Backup::Shelf
  LOCK = "backup-shelf"
  # What came of the old copies: how many are gone from the disk, how many stayed because they hold something of the owner's,
  # the names of those the disk did not let go whole, and those that stay for a document or a package (Backup::Pruning::Spared).
  # And the packages that went with the last copy that had them (`lost`).
  Pruned = Data.define(:removed, :kept, :stuck, :spared, :lost) do
    def initialize(lost: [], **) = super
  end

  attr_reader :folder

  def initialize(folder = Backup::Folder.current, source: nil)
    @folder, @source = folder, source
  end

  # Every folder of a copy's name, newest first. A link of that name is not one.
  def copies
    @copies ||= names.grep(Backup::Copy::NAME).map { folder.path.join(it) }.select { real_folder?(it) }.map { Backup::Copy.new(it) }
      .sort_by { [ it.moment&.to_f || 0, it.name ] }.reverse
  end

  # This Brain's own, newest first. One dated ahead of the clock was made while it was wrong: it goes after all the others.
  def own = copies.select(&:own?).partition { !it.ahead? }.flatten

  def newest = own.find { !it.ahead? }

  # The newest of this Brain's copies that had every original in it when it was made, by its list.
  def newest_whole = own.find(&:whole?)

  def find(name) = copies.find { it.name == name }

  # Keeps this Brain's newest `keep` copies, `latest` always among them whatever the clock says, and takes away the older ones
  # that hold only what Brain put in them and no document or package that would be lost with them: Backup::Pruning has the rule.
  # `latest_read` says `latest` was read back just now, by whoever made it.
  def prune(keep:, latest:, latest_read: false, warned: [])
    others = own.reject { it.name == latest.name }
    leaving, spared, lost = Backup::Pruning.new([ latest, *others ], keep:, source: @source || Backup::Source.new, latest_read:,
      held: Backup::Restore.held_copies, warned:).call
    outcomes = leaving.to_h { [ it.name, take_away(it) ] }
    @copies = nil

    Pruned.new(removed: outcomes.values.count(:gone), kept: outcomes.values.count(:kept), stuck: outcomes.select { |_, came| came == :stuck }.keys, spared:,
      lost: lost.select { |name| leaving.any? { outcomes[it.name] != :kept && it.packages.to_a.include?(name) } })
  end

  # What copies cut short left behind, but for the runs still under way (`busy`, their tokens), and what an earlier deletion
  # could not finish. Only names Brain alone makes, with this Brain's mark, and by a rename first too: a run taken up again
  # meanwhile finds nothing and starts over, never half of what it had.
  def sweep(busy: [])
    ours(Backup::Work::PARTIAL).each { |path, token| discard(path) unless busy.include?(token) }
    ours(Backup::Work::LEAVING).each { |path, _| finish(path) }
  end

  # The hidden folders of copies Brain could not delete whole, for Saúde to name.
  def leftovers = ours(Backup::Work::LEAVING).map { |path, _| path.basename.to_s }

  # Takes what a copy left half made off the disk. Answers whether nothing of it stayed; what did, the next sweep tries again.
  def discard(path)
    finish(aside(path)).zero?
  end

  # A free name for a copy of this moment.
  def free_place(moment)
    base = "brain-backup-#{moment.in_time_zone(Current.zone).strftime("%Y-%m-%d-%H%M%S")}"
    [ base, *(2..99).map { "#{base}-#{it}" } ].map { folder.path.join(it) }.find { !it.exist? && !it.symlink? } or
      raise Backup::Refused.new(:check_failed, what: "no free name")
  end

  private
    # A copy leaves by a rename first, so one half deleted never looks whole, and is read again there, where nobody has it
    # open by its name: a note added or a file changed since the first look puts it back.
    def take_away(copy)
      return :kept unless copy.untouched?

      leaving = aside(copy.path)
      if Backup::Copy.new(leaving).untouched?(every_byte: true)
        erase(leaving).zero? ? :gone : :stuck
      else
        put_back(leaving, copy.path)
        :kept
      end
    end

    # What a rename set aside and nobody finished. A copy with all its files in there was cut before any of them was deleted,
    # and what held then may not hold now: it goes back, and the next prune judges it again.
    def finish(leaving)
      copy = Backup::Copy.new(leaving)

      if copy.all_here?
        put_back(leaving, free_place(copy.moment))
        0
      else
        erase(leaving)
      end
    end

    # A copy's folder has a list of what is Brain's; one half made, or that lost its list, has what Brain writes, by its names.
    def erase(leaving)
      Backup::Eraser.new(leaving, only: Backup::Copy.new(leaving).deletable || half_made(leaving)).call
    end

    def half_made(folder)
      folder.find.filter_map { it.relative_path_from(folder).to_s }.select { it.split("/").first.in?(Backup::Work::HALF_MADE) || it.match?(Backup::Copy::LITTER) }
    end

    def put_back(leaving, place)
      place = free_place(Backup::Copy.new(leaving).moment) if place.exist?
      durable.rename(leaving, place)
    end

    def aside(path)
      folder.path.join("#{Backup::Work::LEAVING}-#{Backup.mark.first(8)}-#{SecureRandom.hex(8)}").tap { durable.rename(path, it) }
    end

    # The real folders of a name only this Brain makes, each with its token.
    def ours(kind)
      pattern = /\A#{Regexp.escape(kind)}-#{Backup.mark.first(8)}-(\h+)\z/
      names.filter_map { |name| [ folder.path.join(name), name[pattern, 1] ] if name.match?(pattern) && real_folder?(folder.path.join(name)) }
    end

    def names
      folder.path.children(false).map(&:to_s).select(&:valid_encoding?)
    rescue SystemCallError
      []
    end

    def real_folder?(path)
      path.lstat.directory?
    rescue SystemCallError
      false
    end

    def durable = Brain::Updater::Durable.new
end
