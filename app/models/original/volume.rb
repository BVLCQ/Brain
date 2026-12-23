# The disk a moved file was on (E-16, P3-12c), for the two things its way back rests on: whether that disk can take the
# file back at all (.links?), and, when Desfazer comes, whether it is the disk in that place now. The captured event keeps
# it. With a stick pulled out, its folder may still be there, on the computer's own disk: a file written there would be
# hidden the moment the stick is back.
#
# A disk is known by where it is mounted and by the day its root was made, which tells two sticks of one name apart where
# the format keeps it (exFAT and FAT keep none). The computer's own root has no such day here: a system update makes it anew.
Original::Volume = Data.define(:mount, :born) do
  class << self
    # The disk of a file or folder that is there, seen as itself, never through a link. A file's is its folder's: some
    # Linux disks (overlay, btrfs) give a file another number than the folder it is in, and Return asks by the folder.
    def of(path)
      here = Pathname(path)
      here = here.dirname unless here.lstat.directory?
      disk = here.lstat.dev
      root = here.ascend.take_while { it.lstat.dev == disk }.last

      new(mount: root.to_s, born: (born(root) unless root.root?))
    end

    # The disk an event kept (#to_h, read back from its JSON); nil for a move recorded before events kept it.
    def from(kept) = (new(**kept.symbolize_keys) if kept.present?)

    # Whether the disk of an open file gives one file two names, which is how a file goes back without ever writing over
    # another (Original::Return). exFAT and FAT do not, and there the system has no other way that fails when the name is
    # taken: an exclusive rename is refused too, and a file written in the place would be half a file under the owner's
    # name if it were cut. A system that cannot say is taken as one that does.
    def links?(file)
      file.pathconf(Etc::PC_LINK_MAX) != 1
    rescue NotImplementedError, SystemCallError
      true
    end

    private
      def born(root)
        Original::Drop::Entry.nanoseconds(root.birthtime)
      rescue NotImplementedError
        nil
      end
  end

  # As the owner knows it: a stick's name is its folder's.
  def name = Original::Drop.shown(File.basename(mount))
end
