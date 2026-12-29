# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "pathname"
require "securerandom"

module Brain
  module Demo
    # The one folder an open demo has, `<temporary folder>/brain-demo-<whose>-<random>` (spec/08 §4), with all of it inside: its
    # data, home, scratch and log, what it says of itself (`status.json`) and whether it was asked to close (`open`). `whose` tells one
    # Brain's demos from another's, and says nothing of where that Brain keeps its data.
    #
    # Closing a demo deletes this folder, so what may be deleted is decided here alone, and nothing is ever deleted by a path
    # somebody wrote down. A folder is a demo's only when all of it holds (`problem`): the name; a real folder, never a link; of
    # this user and closed to the others; and a mark inside, written when it was made, with this very name and this folder's own
    # inode, so a mark copied into another folder vouches for nothing. Its locks say whether a demo still runs in it, never a pid
    # (review-pitfalls 14): one is the supervisor's, the other is held by every process of the demo's Brain, and the system
    # drops both when the last of them dies. Plain Ruby.
    class Folder
      class Unproven < StandardError; end
      class InUse < StandardError; end

      PREFIX = "brain-demo-"
      NAME = /\A#{PREFIX}\h{12}-\h{16}\z/
      MARK = "mark"
      STATUS = "status.json"
      # Whose the previews of `brain extensions preview` are (Brain::Cli::ExtensionKit), instead of a Brain's.
      COMMAND = Digest::SHA256.hexdigest("brain extensions preview")[0, 12]
      # There until somebody asks the demo to close, which is to take it away: that needs no room, and a full disk is just when he
      # wants the demo gone.
      OPEN = "open"
      LOCKS = [ LOCK = "supervisor.lock", BRAIN_LOCK = "brain.lock" ].freeze

      class << self
        # Whose demos these are: a Brain's data folder, folded.
        def key(data_dir) = Digest::SHA256.hexdigest(File.realpath(data_dir))[0, 12]

        # A new folder, with the supervisor's lock already held: the lock comes before the mark, so whoever looks for leftovers
        # meanwhile finds a folder with no mark, which is nobody's to delete, or one in use.
        def create(base:, key:)
          path = Pathname(File.realpath(base)).join("#{PREFIX}#{key}-#{SecureRandom.hex(8)}")
          made = Dir.mkdir(path, 0o700)
          lock = File.open(path.join(LOCK), File::RDWR | File::CREAT | File::EXCL, 0o600).tap { it.flock(File::LOCK_EX) }
          File.open(path.join(OPEN), File::WRONLY | File::CREAT | File::EXCL, 0o600).close
          File.open(path.join(MARK), File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write(mark_of(path, File.lstat(path))) }
          [ new(path), lock ]
        rescue SystemCallError
          # No room for the mark: the folder this very call made, with at most three empty files of its own, is nobody's yet.
          lock&.close
          if made
            FileUtils.rm_f([ LOCK, OPEN, MARK ].map { path.join(it) })
            Dir.rmdir(path)
          end
          raise
        end

        # This Brain's demo folders, the proven ones alone.
        def all(base:, key:)
          Dir.children(base).grep(NAME).select { it.start_with?("#{PREFIX}#{key}-") }.sort.map { new(File.join(File.realpath(base), it)) }.select(&:proven?)
        rescue SystemCallError
          []
        end

        def mark_of(path, stat) = "#{File.basename(path)} #{stat.ino}\n"
      end

      attr_reader :path

      def initialize(path)
        @path = Pathname(path.to_s)
      end

      def data = path.join("data")
      def home = path.join("home")
      def scratch = path.join("tmp")
      def programs = path.join("bin")
      def log = path.join("log")

      # The one package this demo previews, copied in before it starts (Brain::Cli::ExtensionKit, ::Demo): `package/<name>/`, or nothing, also once the
      # folder is on its way out.
      def package = path.join("package")
      def previewed
        package.children.first if package.directory?
      rescue SystemCallError
        nil
      end

      # Whether it ends with the Brain that opened it: a draft's preview, and neither the bakery's demo nor a command's preview.
      def ends_with_brain? = !previewed.nil? && !path.basename.to_s.start_with?("#{PREFIX}#{COMMAND}-")

      # Why this is not a demo's folder, or nil when it is one.
      def problem
        return "not a demo's name" unless path.absolute? && path.cleanpath == path && NAME.match?(path.basename.to_s)

        stat = path.lstat
        if !stat.directory? then "not a folder"
        elsif stat.uid != Process.uid || stat.mode.anybits?(0o077) then "not this user's alone"
        elsif !path.join(MARK).lstat.file? || path.join(MARK).read(512) != self.class.mark_of(path, stat) then "not its mark"
        end
      rescue SystemCallError => error
        error.class.name
      end

      def proven? = problem.nil?

      def held? = LOCKS.any? { !free?(it) }
      def brain_gone? = free?(BRAIN_LOCK)

      # The lock every process of the demo's Brain holds, for the one that starts it.
      def lock_for_brain
        File.open(path.join(BRAIN_LOCK), File::RDWR | File::CREAT, 0o600).tap { it.flock(File::LOCK_EX | File::LOCK_NB) or raise InUse, path.to_s }
      end

      # What the supervisor last said: `state` (preparing, ready or failed), the `step` it is at or failed on, and, once ready,
      # its `port` and when it ends by itself (`ends_at`, in seconds).
      def status
        read = JSON.parse(path.join(STATUS).read)
        read.is_a?(Hash) ? read : {}
      rescue SystemCallError, JSON::ParserError
        {}
      end

      def say(**status)
        draft = path.join("#{STATUS}.partial")
        File.write(draft, JSON.generate(status), perm: 0o600)
        File.rename(draft, path.join(STATUS))
      end

      def ask_to_close = FileUtils.rm_f(path.join(OPEN))
      # So is one whose folder is gone (its disk went, somebody took it away), which nobody could ask any more.
      def asked_to_close? = !path.join(OPEN).exist?

      # Deletes the folder and all in it, for good, and nothing else: it refuses one that is not proven, or in use (`holding` is
      # the lock its own supervisor has), and works from inside the very folder it proved, so a name changed meanwhile leads
      # nowhere else. A link inside goes as a link. The locks go after the rest, so it reads as in use until then, and the mark
      # goes last: a deletion cut short leaves a folder that is still a demo's, for the next look. Only bin/brain-demo calls it, a
      # process of its own, because it changes the folder that process works in.
      def delete(holding: nil)
        inside(holding) do |entries|
          FileUtils.rm_r(entries - LOCKS - [ MARK ])
          FileUtils.rm_f(LOCKS)
          File.unlink(MARK)
        end
        Dir.rmdir(path)
      end

      # Gives back the room a demo that failed had taken, and keeps what it says and its log. The same rules as `delete`.
      def make_room(holding: nil)
        inside(holding) { |entries| FileUtils.rm_r(entries & [ data, home, scratch ].map { it.basename.to_s }) }
      end

      private
        def inside(holding)
          raise Unproven, "#{path}: #{problem}" unless proven?

          taken = []
          (LOCKS - [ holding ]).each { taken << take(it) }
          Dir.open(path) do |folder|
            Dir.fchdir(folder.fileno) do
              raise Unproven, "#{path}: changed" unless File.read(MARK, 512) == self.class.mark_of(path, File.stat("."))

              yield folder.children
            end
          end
        ensure
          taken&.compact&.each(&:close)
        end

        def free?(name)
          take(name, File::LOCK_SH)&.close
          true
        rescue InUse
          false
        end

        # The lock, held by whoever keeps the file open; nil when there is none to hold.
        def take(name, how = File::LOCK_EX)
          file = File.open(path.join(name), File::RDONLY | File::NOFOLLOW)
          return file if file.flock(how | File::LOCK_NB)

          file.close
          raise InUse, path.to_s
        rescue Errno::ENOENT
          nil
        end
    end
  end
end
