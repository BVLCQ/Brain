# frozen_string_literal: true

require "fileutils"
require "pathname"

module Brain
  # Where an installed Brain keeps its SQLite files: `<data>/storage/` (spec/01 §3). A Brain installed before issue #218
  # kept them at the data folder's root, so the installer, before it prepares the databases, and Puma, before the app
  # opens one, move each set there (spec/08 §2 step 4):
  #
  # - at the root and not in storage/: moved, with its -wal and -shm, by a rename on the same disk;
  # - in both places, the main file in each: both left as they are; Brain uses storage/'s, and Saúde reports the other
  #   (Health::Checks);
  # - only a -wal, -shm or -journal in storage/, with no main file there and nothing at the root to finish a move with
  #   (or the same side file in both places): no one can say which belongs to which, so it raises Stray and moves
  #   nothing, and Brain does not start until the owner looks;
  # - in neither: nothing.
  #
  # A failed install gives a moved set back (move_back!), by the same rename, and so does a move that failed partway:
  # each set is announced before it moves, the one cut short included. Nothing is ever deleted or written over. Plain Ruby, no Rails: Puma's config and the install task load it before the
  # app boots.
  class StorageLocation
    DIRECTORY = "storage"
    # Where Saúde's fix puts the root's copy of a set found in both places, one folder per time it ran.
    SET_ASIDE = "storage-set-aside"

    # config/database.yml's production databases, by file name (test/static/app_config_test.rb holds them equal).
    DATABASES = %w[ production production_cache production_queue production_cable ].freeze

    # The main file last: a move cut short leaves it at the root, so the next run finishes the set, and a -wal, which
    # holds committed rows, never ends up apart from its database.
    SUFFIXES = [ "-journal", "-wal", "-shm", "" ].freeze

    # Side files in storage/ that no main file there or at the root explains: Brain would open an empty database beside them.
    class Stray < StandardError; end

    Report = Data.define(:moved, :conflicts)

    attr_reader :data_dir

    def initialize(data_dir)
      @data_dir = Pathname(data_dir)
    end

    def storage_dir = data_dir.join(DIRECTORY)

    # Each set is announced to the block before its first rename, so a caller that sees the move fail (a refused rename)
    # still knows every set that may be, whole or in part, in storage/ (move_back! gives them back).
    def relocate!
      refuse_strays!
      moved = DATABASES.select { movable?(it) }
      if moved.any?
        storage_dir.mkpath
        storage_dir.chmod(0o700)
        moved.each do |name|
          yield name if block_given?
          move(name)
        end
      end
      Report.new(moved:, conflicts:)
    end

    # The databases found in both places, which only the owner sorts out.
    def conflicts
      DATABASES.select { conflict?(it) }
    end

    # The installer's undo when a step after the move fails and the version that ran stays current: each named set goes
    # back to the root by a rename, the main file first and its side files after, only where the root's place is free: a
    # rollback cut short then looks like a forward move cut short (a main file at the root, its -wal still in storage/),
    # which the next relocate! finishes.
    # Answers the names whose files are all back.
    def move_back!(names)
      names = DATABASES & Array(names).map(&:to_s)
      names.each { move(it, from: :storage) }
      names.reject { |name| SUFFIXES.any? { new_path(name, it).exist? } }
    end

    # Saúde's fix for a set in both places, which the owner asks for: the root's copy moves into its own folder under
    # storage-set-aside/, so both stay and the warning ends. Answers each move, from and to, relative to the data folder.
    def set_aside!(stamp)
      folder = data_dir.join(SET_ASIDE, stamp)

      conflicts.flat_map do |name|
        folder.mkpath
        SUFFIXES.filter_map do |suffix|
          from = old_path(name, suffix)
          to = folder.join(from.basename)
          next unless from.exist? && !to.exist?

          File.rename(from, to)
          [ relative(from), relative(to) ]
        end
      end
    end

    # The undo of set_aside!: each file goes back to the root, if its place there is still free.
    def restore!(moves)
      moves.each do |from, to|
        source, target = data_dir.join(to), data_dir.join(from)
        File.rename(source, target) if source.exist? && !target.exist?
      end
    end

    def old_path(name, suffix = "") = data_dir.join("#{name}.sqlite3#{suffix}")
    def new_path(name, suffix = "") = storage_dir.join("#{name}.sqlite3#{suffix}")

    private
      def movable?(name)
        old_path(name).file? && !conflict?(name)
      end

      # A main file at the root and one in storage/: Brain uses storage/'s. A side file alone in storage/ is not a "both":
      # it is the half of a move cut short, which the next run ends, or a stray (refuse_strays!).
      def conflict?(name)
        old_path(name).file? && new_path(name).file?
      end

      def stray?(name)
        return false if new_path(name).file?

        in_storage = SUFFIXES.select { new_path(name, it).exist? }
        in_storage.any? && (!old_path(name).file? || in_storage.any? { old_path(name, it).exist? })
      end

      def refuse_strays!
        strays = DATABASES.select { stray?(it) }
        return if strays.empty?

        files = strays.flat_map { |name| SUFFIXES.filter_map { new_path(name, it).basename.to_s if new_path(name, it).exist? } }
        raise Stray, "A pasta #{storage_dir} tem arquivos de banco de dados sem o arquivo principal (#{files.join(", ")}) " \
          "e não sei a qual banco eles pertencem. Nada foi movido nem apagado: olhe a pasta, tire os arquivos que sobraram " \
          "dela e tente de novo."
      end

      def relative(path) = path.relative_path_from(data_dir).to_s

      def move(name, from: :root)
        (from == :root ? SUFFIXES : SUFFIXES.rotate(-1)).each do |suffix|
          source, target = from == :root ? [ old_path(name, suffix), new_path(name, suffix) ] : [ new_path(name, suffix), old_path(name, suffix) ]
          File.rename(source, target) if source.exist? && !target.exist?
        end
      end
  end
end
