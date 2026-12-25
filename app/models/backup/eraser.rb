# Takes a folder of Brain's off the disk, file by file, and says what stayed (Backup::Shelf). `FileUtils.rm_rf` hides what it
# could not delete, and an exFAT disk lists a name with an accent in one spelling and deletes it only by the other: old copies
# stayed there, hidden, with the owner's documents in them, and Brain said they were gone (review of PR #106).
#
# A name the disk says is not there is tried in its other two spellings. What counts is what the folder still lists at the end,
# never what a call answered. With `only`, the paths Brain put there, nothing else is deleted, however late it came in. The
# list a copy is known by goes last, so one cut short halfway can still be told apart from the owner's things.
#
# Just before each deletion the folder has to be the very one that was listed: once it is another, or a link stands in its place,
# nothing more goes in it.
class Backup::Eraser
  LAST = Backup::Copy::MANIFEST

  # The disk itself; a test hands one that fails.
  module Disk
    module_function

    def children(folder) = Dir.children(folder)
    def folder?(path) = File.lstat(path).directory?
    def unlink(path) = File.unlink(path)
    def rmdir(path) = Dir.rmdir(path)
    # Which folder this is, by its place on the disk; nil for a link, or none.
    def place(path) = File.lstat(path).then { [ it.ino, it.dev ] if it.directory? }
  end

  # One file, by whichever spelling the disk takes.
  def self.delete(file) = new(file.dirname).take(file.dirname.to_s, file.basename.to_s) { Disk.unlink(it) }

  def initialize(folder, only: nil, disk: Disk)
    @folder, @only, @disk = folder.to_s, only&.to_set, disk
  end

  # How many files stayed; 0 only when the folder itself is gone.
  def call
    empty @folder, nil
    left = files_in(@folder, nil)

    if (left - [ LAST ]).empty?
      take(@folder, LAST) { @disk.unlink(it) } if left.any?
      take(File.dirname(@folder), File.basename(@folder)) { @disk.rmdir(it) }
    end
    there?(@folder) ? [ (left - [ LAST ]).size, 1 ].max : 0
  end

  # Runs the block with the name as it is listed, then as it may be stored, until one is there. A disk that refuses is not
  # asked again.
  def take(folder, name)
    [ name, *spellings(name) ].uniq.each do |spelling|
      return yield(File.join(folder, spelling))
    rescue Errno::ENOENT
      next
    rescue SystemCallError
      return
    end
  end

  private
    def empty(folder, inside)
      place = place_of(folder) or return

      children(folder).each do |name|
        path, relative = File.join(folder, name), [ inside, name ].compact.join("/")

        if folder?(path)
          empty path, relative
          take(folder, name) { @disk.rmdir(it) if place_of(folder) == place }
        elsif relative != LAST && (@only.nil? || @only.include?(relative))
          take(folder, name) { @disk.unlink(it) if place_of(folder) == place }
        end
      end
    end

    def place_of(folder)
      @disk.place(folder)
    rescue SystemCallError
      nil
    end

    def spellings(name)
      text = name.dup.force_encoding(Encoding::UTF_8)
      text.valid_encoding? ? [ text.unicode_normalize(:nfc), text.unicode_normalize(:nfd) ] : []
    end

    def files_in(folder, inside)
      children(folder).flat_map do |name|
        relative = [ inside, name ].compact.join("/")
        folder?(File.join(folder, name)) ? files_in(File.join(folder, name), relative) : [ relative ]
      end
    end

    def children(folder)
      @disk.children(folder)
    rescue SystemCallError
      []
    end

    def folder?(path)
      @disk.folder?(path)
    rescue SystemCallError
      false
    end

    def there?(folder)
      @disk.folder?(folder)
      true
    rescue Errno::ENOENT
      false
    rescue SystemCallError
      true
    end
end
