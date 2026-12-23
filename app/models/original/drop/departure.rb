# The one dangerous step of a move: the owner's file leaves its place (E-16, P3-12c). It runs only after the original's row
# and event are committed and on the disk (Original::Drop), and it never deletes a file it has not just checked under a
# name nobody else uses. All along it holds the move's lock (Original::MoveLock), so no undo comes in between:
#
# 0. Brain's copy is read whole, and has the bytes;
# 1. the file is renamed, in its own folder, to a private name that the captured event already keeps (its `mark`);
# 2. there it is read again: the same file, of the same size and time, with the bytes Brain stored and no other
#    (Original::Drop.forked?);
# 3. only then is it deleted. One that is anything else goes back to its name, never over what took the name meanwhile.
#
# A crash between 1 and 3 leaves the file whole under the private name, which says what it is and which the event names,
# so Saúde finds it, tells the owner and puts it back (Original::MoveLeftover).
class Original::Drop::Departure
  # The file's name while it leaves, in its own folder.
  def self.name_of(mark) = "saindo-para-o-brain-#{mark}"

  # Gives a file under its private name its own name back, or leaves it where it is: every way of doing it fails when the
  # name is taken. A disk with no hard links (exFAT) has no such way for a file, so there it stays, named to the owner.
  def self.bring_back(aside, path)
    stat = File.lstat(aside)

    if stat.symlink?
      File.symlink(File.readlink(aside), path)
      File.delete(aside)
    elsif stat.directory?
      File.rename(aside, path)
    else
      # Both names are already this one file's when a kill came between these two lines.
      File.link(aside, path) unless File.exist?(path) && File.identical?(aside, path)
      File.delete(aside)
    end
    true
  rescue SystemCallError
    false
  end

  def initialize(entry, sha256:, mark:, stored:)
    @entry, @sha256, @stored = entry, sha256, stored
    @aside = File.join(File.dirname(entry.path), self.class.name_of(mark))
  end

  def aside_name = File.basename(@aside)

  # `:gone`, `:stayed` in its place, or `:aside`, under the private name.
  def run
    return :stayed unless @entry.same_file?(File.lstat(@entry.path)) && stored? && !taken?(@aside)

    File.rename(@entry.path, @aside)
    if as_stored?
      File.delete(@aside)
      :gone
    else
      stay
    end
  rescue SystemCallError
    taken?(@aside) ? stay : :stayed
  end

  private
    # Brain's copy is read again too: nothing leaves on the word of a row (apps/brain #86).
    def stored?
      File.size(@stored) == @entry.size && File.open(@stored, "rb") { Original::Shelf.sha256_of(it) } == @sha256
    end

    # Read between two looks, so a write that lands while it is read is seen.
    def as_stored?
      @entry.same_file?(File.lstat(@aside)) &&
        Original::Drop.open(@entry.with(path: @aside), same: :same_file?) { Original::Shelf.sha256_of(it) } == @sha256 &&
        @entry.same_file?(File.lstat(@aside)) && !Original::Drop.forked?(@aside)
    rescue Original::Drop::Copy::Changed
      false
    end

    def stay
      self.class.bring_back(@aside, @entry.path) ? :stayed : :aside
    end

    def taken?(path)
      File.lstat(path).present?
    rescue SystemCallError
      false
    end
end
