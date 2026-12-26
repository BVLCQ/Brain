# The files of one export in its folder, across its versions: the two in their place (`brain-goal-1.md` and `.html`, always
# the same names, E-18), and in `.previous/` every version that is not. A kept version's name holds the start of its own
# digest, so a file says by itself which one it is, and whether it is whole.
#
# Bytes Brain knows are not a leave to act. A file moves only while a change of Export's is under way, and only when it is one
# of the two versions that change is between; any other, an older version he put back included, is the owner's, and nothing
# moves. Even then:
#
# 1. the file is renamed to a private name in `.previous/` and read again there, as it may have changed since the look: one
#    that did goes back;
# 2. it gets its kept name, by a link, and loses the private one;
# 3. the version that stands gets its place, by a link too, which the system refuses when the name was taken meanwhile.
#
# So each file is whole under some name at every step and nothing is ever written over. What is deleted is a second name of a
# file that has another, a draft, or a file this very export made and could not use: never a kept version, whoever knows it.
class Export::Shelf
  EXTENSIONS = %w[ md html ].freeze
  KEPT_IN = ".previous"

  # `known` are the digests of the versions a change is between, by extension.
  def initialize(folder, name, known)
    @folder, @name, @known = folder.path, name, known
    @kept, @mark = @folder.join(KEPT_IN), Backup.mark.first(8)
  end

  # The extensions with a known version in their place; raises when what is there is not one. Nothing moves.
  def in_place
    judge_kept
    EXTENSIONS.select { standing(it) }
  end

  # Writes the files of a new version among the kept ones, flushed and read back, and answers their digests. `made` gets what
  # was not there before: { "md" => digest }.
  def keep(files, made)
    @kept.mkdir(0o700) unless present?(@kept)
    digests = files.to_h { |extension, text| [ extension, keep_one(extension, text.b, made) ] }
    flush(@kept, @folder)
    digests
  end

  # Takes the places to `wanted` ({ "md" => digest }; none for no version). Every place is judged before the first move. A
  # version with no file anywhere was taken away by the owner, and its place stays as he left it.
  def settle(wanted)
    judge_kept
    EXTENSIONS.each { bring_back_cut(it) }
    moving = EXTENSIONS.index_with { standing(it) }.reject { |extension, digest| digest == wanted[extension] }
    moving.each { |extension, digest| refuse_over(extension, digest) if digest }
    moving.each { |extension, digest| take_out(extension, digest) if digest }
    moving.each_key { |extension| put_in(extension, wanted[extension]) if whole?(extension, wanted[extension]) }
    wanted.each { |extension, digest| drop_second_name(extension, digest) }
    flush(@kept, @folder) if moving.any? && present?(@kept)
  end

  # Whether a version's file is on this disk, kept or in its place.
  def holds?(extension, digest) = whole?(extension, digest) || digest_of(place(extension)) == digest

  # The bytes of a version, kept or in its place, or nil when neither file is that version any more.
  def read(extension, digest)
    [ place(extension), kept(extension, digest) ].each do |path|
      bytes = open_plain(path) { it.binmode.read }
      return bytes if bytes && Digest::SHA256.hexdigest(bytes) == digest
    end
    nil
  end

  # Takes away what this export made and could not use, while it is what it made, and the drafts a kill left.
  def drop(made)
    made.each { |extension, digest| kept(extension, digest).delete if whole?(extension, digest) }
    @kept.children.each { it.delete if it.basename.to_s.match?(/\A\.#{Regexp.escape(@name)}-#{@mark}-\h{16}\.novo\z/) } if present?(@kept)
  end

  private
    def place(extension) = @folder.join("#{@name}.#{extension}")
    def kept(extension, digest) = @kept.join("#{@name}-#{@mark}-#{digest.first(16)}.#{extension}")
    def leaving(extension) = @kept.join("#{@name}-#{@mark}.#{extension}.saindo")

    def judge_kept
      refuse :previous_not_folder if present?(@kept) && !@kept.lstat.directory?
    end

    def keep_one(extension, bytes, made)
      digest = Digest::SHA256.hexdigest(bytes)
      return digest if whole?(extension, digest) || standing(extension) == digest
      refuse_unless_whole(extension, digest)

      draft = @kept.join(".#{@name}-#{@mark}-#{SecureRandom.hex(8)}.novo")
      File.open(draft, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |file|
        file.binmode.write(bytes)
        file.flush
        durable.sync(file)
      end
      refuse :disk_failed unless digest_of(draft) == digest
      File.link(draft, kept(extension, digest))
      made[extension] = digest
    ensure
      draft.delete if draft && present?(draft)
    end

    # The digest of the version in the place, or nil when the place is free. Its name is compared as the disk has it: a Mac's
    # disk answers for `Brain-Goal-1.md` too, and that one is not Brain's. A file iCloud took off this disk leaves only a mark.
    def standing(extension)
      place = place(extension)
      refuse :syncing, name: place.basename.to_s if present?(@folder.join(".#{place.basename}.icloud"))
      return unless present?(place)

      digest = digest_of(place)
      digest if (known?(extension, digest) && @folder.children(false).include?(place.basename)) || refuse_not_ours(place)
    end

    # What stands where the file has to go, in `.previous/`: one he left there, or changed.
    def refuse_over(extension, digest)
      refuse_changed(leaving(extension)) if present?(leaving(extension))
      refuse_unless_whole(extension, digest)
    end

    def refuse_unless_whole(extension, digest)
      refuse_changed(kept(extension, digest)) if present?(kept(extension, digest)) && !whole?(extension, digest)
    end

    def take_out(extension, digest)
      File.rename(place(extension), leaving(extension))
      flush(@kept, @folder)
      bring_back_cut(extension)
      refuse_not_ours(place(extension)) unless whole?(extension, digest)
    end

    def put_in(extension, digest)
      File.link(kept(extension, digest), place(extension))
      flush(@folder)
    rescue Errno::EEXIST
      refuse_not_ours(place(extension))
    end

    # `put_in` leaves the file with both names, and one changed in its place would change among the kept.
    def drop_second_name(extension, digest)
      kept = kept(extension, digest)
      kept.delete if present?(kept) && present?(place(extension)) && File.identical?(kept, place(extension))
    end

    # What is under the private name goes on to its kept one when it is a version's, and back to its place when it is not.
    def bring_back_cut(extension)
      leaving = leaving(extension)
      return unless present?(leaving)

      digest = digest_of(leaving)
      if known?(extension, digest)
        refuse_unless_whole(extension, digest)
        File.link(leaving, kept(extension, digest)) unless whole?(extension, digest)
        flush(@kept)
        leaving.delete
      else
        Original::Drop::Departure.bring_back(leaving, place(extension))
      end
    end

    def known?(extension, digest) = digest.present? && @known.fetch(extension, []).include?(digest)

    def whole?(extension, digest) = digest.present? && digest_of(kept(extension, digest)) == digest

    def digest_of(path) = open_plain(path) { Original::Shelf.sha256_of(it) }

    # nil for what is no plain file, is not there or cannot be read. A link is never followed.
    def open_plain(path, &)
      File.open(path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK, &) if path.lstat.file?
    rescue Errno::ENOENT, Errno::ELOOP, Errno::EACCES
      nil
    rescue Errno::EDEADLK, Errno::ETIMEDOUT, Errno::EAGAIN, Errno::EBUSY
      refuse :syncing, name: path.basename.to_s
    end

    def present?(path)
      path.lstat.present?
    rescue Errno::ENOENT
      false
    end

    def flush(*folders) = folders.each { durable.dir(it) }
    def durable = Original::Shelf.durable
    def refuse_not_ours(path) = refuse(:not_ours, name: path.basename.to_s)
    def refuse_changed(path) = refuse(:kept_changed, name: path.basename.to_s)
    def refuse(reason, **values) = raise(Export::Refused.new(reason, **values))
end
