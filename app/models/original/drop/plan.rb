# What a drop of these paths takes, as the walk finds them, with nothing written (E-16, P3-12, P3-12c). The move's dialog
# shows it and its ticket binds it; the copies are then made of these very files, never of the paths again.
#
# Every file has one path, worked out once, here: the owner's, whole from the disk's root and as he typed it (a space in
# a name is the name's), read through the links of its folders. So what is shown, read, recorded and taken away is one
# file. A path with `.` or `..` in it is refused, because the system and a reader disagree on where it leads past a link.
# A link is never followed: it is looked at as itself, with no slash after it, skipped and named.
class Original::Drop::Plan
  # One drop is one change, and one change is what Desfazer takes back together. A bigger folder comes in parts.
  MAX_FILES = Event::Undoable::TOGETHER_MAX
  # What one drop copies inside the owner's click: each byte is read twice, copied and then read back, and twice more
  # before a moved file leaves. 1 GB took a copy 4 to 6 s on a Mac, and a move 9 to 18 s.
  MAX_BYTES = 1.gigabyte
  # The most names the walk looks at, so a folder of a million empty folders ends too.
  MAX_NAMES = 2_000

  # The words of each of Reach's reasons.
  REFUSALS = { root: :path_root, home: :path_home, brain: :path_inside_brain, private: :path_private, hidden: :path_hidden, secret: :path_secret,
    moving: :path_moving }.freeze

  # `skipped` are the links and the special files (a socket, a device), `missing` the paths that are not there,
  # `unreadable` what the system does not let Brain read, `withheld` what a folder holds that a drop never takes
  # (Reach), `forked` the files a move leaves because Brain would not keep all of their bytes (Original::Drop.forked?),
  # `empty` the files with nothing in them that a move leaves on a disk like a USB stick's (exFAT, FAT), which gives such a
  # file another number when it is renamed, so nobody could tell it from another file on its way out, and `hidden` how
  # many hidden names a folder had.
  attr_reader :files, :skipped, :missing, :unreadable, :withheld, :forked, :empty, :hidden

  # Of a move, the disk each file is on, by the file's path; and the files that Desfazer could not take back to theirs
  # (Original::Volume.links?), which the dialog says before he confirms.
  attr_reader :volumes

  def one_way = files.map(&:path) & @one_way

  def initialize(paths, move: false)
    given = Array(paths).map(&:to_s).reject { it.scrub.match?(/\A[[:space:]]*\z/) }.uniq
    refuse :paths_blank if given.empty?

    @move = move
    @files, @skipped, @missing, @unreadable, @withheld, @forked, @empty, @hidden, @names = {}, [], [], [], [], [], [], 0, 0
    @volumes, @one_way = {}, []
    @reach = Original::Drop::Reach.new
    given.each { take(it) }
    @files = @files.values.sort_by(&:path)
    [ @skipped, @missing, @unreadable, @withheld, @forked, @empty ].each(&:uniq!)
    refuse :too_many_bytes, max: MAX_BYTES / 1.gigabyte if @files.sum(&:size) > MAX_BYTES
  end

  private
    def take(text)
      path = whole(text)
      refuse_forbidden(path, text)
      stat = File.lstat(path)

      if stat.symlink?
        @skipped << path
      else
        real = File.realpath(path)
        refuse_forbidden(real, text)
        found = File.lstat(real)
        # Swapped between the two looks: it is not the file he named.
        raise Errno::ENOENT unless [ found.dev, found.ino ] == [ stat.dev, stat.ino ]

        visit(real, found, typed: text)
      end
    rescue Errno::ENOENT, Errno::ENOTDIR, Errno::ELOOP, Errno::ENAMETOOLONG
      @missing << text
    rescue SystemCallError
      @unreadable << text
    end

    def whole(text)
      unless text.valid_encoding? && text.start_with?("/") && text.exclude?("\0") && (text.split("/") & %w[ . .. ]).empty?
        refuse :path_not_whole, path: shown(text)
      end

      text.sub(%r{(?<=.)/+\z}m, "")
    end

    def visit(path, stat, typed: nil)
      if stat.symlink? then @skipped << path
      elsif stat.file? then add(path, stat, typed)
      elsif stat.directory? then walk(path)
      else @skipped << path
      end
    end

    def walk(folder)
      names(folder).sort.each do |name|
        path = File.join(folder, name)

        if name.start_with?(".") then @hidden += 1
        elsif !name.valid_encoding? then @unreadable << path.scrub
        elsif @reach.reason(path) then @withheld << path
        else look_at(path)
        end
      end
    rescue SystemCallError
      @unreadable << folder
    end

    def look_at(path)
      visit(path, File.lstat(path))
    rescue SystemCallError
      @unreadable << path
    end

    def names(folder)
      [].tap do |names|
        Dir.each_child(folder, encoding: Encoding::UTF_8) do |name|
          refuse :too_many_names, max: MAX_NAMES if (@names += 1) > MAX_NAMES
          names << name
        end
      end
    end

    # A file typed twice, or typed and in a folder typed with it, is one file.
    def add(path, stat, typed)
      entry = Original::Drop::Entry.of(path, stat)

      if @reach.own_file?(entry)
        typed ? refuse(:path_inside_brain, path: shown(typed)) : @withheld << path
      elsif @reach.secret_bytes?(entry.name, head(entry))
        typed ? refuse(:path_secret, path: shown(typed)) : @withheld << path
      elsif @move && Original::Drop.forked?(path)
        @forked << path
      elsif entry.size.zero? && @one_way.include?(path)
        @empty << path
      else
        @volumes[path] = Original::Volume.of(path) if @move
        @files[path] = entry
        refuse :too_many_files, max: MAX_FILES if @files.size > MAX_FILES
      end
    rescue SystemCallError
      @unreadable << path
    end

    def head(entry)
      Original::Drop.open(entry) do |file|
        @one_way << entry.path if @move && !Original::Volume.links?(file)
        file.read(Original::Drop::Reach::HEAD).to_s
      end
    end

    def refuse_forbidden(path, text)
      if (why = @reach.reason(path))
        refuse REFUSALS.fetch(why), path: shown(text)
      end
    end

    def shown(text)
      Original::Drop.shown(text).truncate(200)
    end

    def refuse(key, **details)
      raise Original.refusal(:captured, key, field: :paths, **details)
    end
end
