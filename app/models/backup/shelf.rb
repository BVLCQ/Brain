# The copies in the owner's folder (spec/06 §6): what the page lists, and what Brain may take away. The folder is the truth:
# a copy the owner deleted is gone, and one another computer put there is shown and never touched.
class Backup::Shelf
  LOCK = "backup-shelf"

  attr_reader :folder

  def initialize(folder = Backup::Folder.current)
    @folder = folder
  end

  # Every folder of a copy's name, newest first. A link of that name is not one.
  def copies
    @copies ||= names.grep(Backup::Copy::NAME).map { folder.path.join(it) }.select { real_folder?(it) }.map { Backup::Copy.new(it) }
      .sort_by { [ it.moment&.to_f || 0, it.name ] }.reverse
  end

  def newest = copies.find(&:own?)

  def find(name) = copies.find { it.name == name }

  # Keeps this Brain's newest `keep` copies, `latest` always among them whatever the clock says, and takes away the older
  # ones: a copy of this Brain's own mark that holds only what Brain put in it. Answers how many went, and how many had to
  # stay because they hold something of the owner's. A copy leaves by a rename first, so one half deleted never looks whole.
  def prune(keep:, latest:)
    old = copies.select { it.own? && it.name != latest.name }.drop(keep - 1)
    mine, touched = old.partition(&:untouched?)
    mine.each { remove(it.path) }
    @copies = nil
    { removed: mine.size, kept: touched.size }
  end

  # What copies cut short left behind, but for the runs still under way (`busy`, their tokens). Only names Brain alone makes,
  # with this Brain's mark, and by a rename first too: a run taken up again meanwhile finds nothing and starts over, never
  # half of what it had.
  def sweep(busy: [])
    pattern = /\A(?:#{Regexp.escape(Backup::Work::PARTIAL)}|#{Regexp.escape(Backup::Work::LEAVING)})-#{Backup.mark.first(8)}-(\h+)\z/
    names.each do |name|
      token = name[pattern, 1]
      remove(folder.path.join(name)) if token && busy.exclude?(token) && real_folder?(folder.path.join(name))
    end
  end

  private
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

    def remove(path)
      leaving = folder.path.join("#{Backup::Work::LEAVING}-#{Backup.mark.first(8)}-#{SecureRandom.hex(8)}")
      Brain::Updater::Durable.new.rename(path, leaving)
      FileUtils.rm_rf(leaving)
    end
end
