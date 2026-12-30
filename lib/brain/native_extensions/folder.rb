# frozen_string_literal: true

require "etc"
require "pathname"

module Brain
  module NativeExtensions
    # `<data>/extensions-dev/`, the one place native code loads from (N-06, spec/11 §8), and what each extension's folder
    # must be before any of its code runs. Everything is judged by `lstat`, never by following a link:
    #
    # - the folder itself and each extension's folder are real folders, owned by this user and writable by no one else
    #   (the group may write only when it is the user's own private group);
    # - an extension is named like any (Manifest::NAME), so no name walks out with `..` or a slash;
    # - nothing inside is a link (a symlink would let a file outside the folder load), a device, a pipe or a socket,
    #   nothing is owned by another user or writable by anyone but the owner, and the tree stays small;
    # - no new gems (ADR-0008, the install stays compiler-free): no Gemfile, gems.rb or gemspec, and no Ruby file that
    #   installs or inlines a gem (`bundler/inline`, `Gem.install`, `Gem::Installer`).
    #
    # Plain Ruby: the boot judges the folder before Rails starts.
    class Folder
      MANIFEST = "extension.yml"
      MAX_ENTRIES = 5_000
      MAX_SCANNED_BYTES = 2 * 1024 * 1024
      GEM_FILES = /\A(?:Gemfile(?:\.lock)?|gems\.(?:rb|locked)|.+\.gemspec)\z/
      GEM_CODE = /bundler\/inline|\bGem\.install\b|\bGem::Installer\b|\bgemfile\s*(?:\(|do\b)/

      # One extension found in the folder: its name, its folder, and the problem that refuses it (a key of
      # `native_extensions.problems`), or nil.
      Found = Struct.new(:name, :dir, :problem, keyword_init: true) do
        def ok? = problem.nil?
      end

      attr_reader :root

      # `private_gid` is this user's own group when it has one (Linux's user private groups, whose umask 002 leaves what
      # an agent writes group-writable): nil when the user's group is shared, as macOS's `staff` is.
      def initialize(root, uid: Process.uid, private_gid: self.class.private_gid)
        @root = Pathname(root)
        @uid = uid
        @private_gid = private_gid
      end

      # The user's primary group, when it is named after the user and has no other member.
      def self.private_gid
        group = Etc.getgrgid(Process.egid)
        Process.egid if group && group.name == Etc.getpwuid(Process.uid)&.name && group.mem.empty?
      rescue ArgumentError, SystemCallError
        nil
      end

      # The problem with the folder itself, or nil. A folder that is not there is no problem: there is nothing to load.
      def problem
        stat = root.lstat
        return "root_link" if stat.symlink?
        return "root_not_folder" unless stat.directory?

        "root_foreign" unless owned?(stat)
      rescue Errno::ENOENT
        nil
      end

      def exists? = root.directory? && !root.symlink?

      # Every extension folder in it, in name order, each judged; nothing when the folder itself is refused.
      def extensions
        return [] if !exists? || problem

        root.children.select { entry_folder?(it) }.sort.map { judge(it) }
      rescue SystemCallError
        []
      end

      # One extension by name, judged; nil when its folder is not there.
      def find(name)
        return nil unless name.is_a?(String) && NAME.match?(name)
        return Found.new(name:, dir: root.join(name), problem: problem) if problem

        dir = root.join(name)
        judge(dir) if entry_folder?(dir) || dir.symlink?
      end

      # One folder judged alone, wherever it stands: where the author keeps it is no place code loads from, so nothing is asked of that.
      def alone(name) = judge(root.join(name))

      private
        def entry_folder?(path)
          path.lstat.directory? || path.lstat.symlink?
        rescue SystemCallError
          false
        end

        def judge(dir)
          name = dir.basename.to_s
          Found.new(name:, dir:, problem: name_problem(name) || tree_problem(dir) || layout_problem(dir, name))
        end

        def name_problem(name)
          "name" unless NAME.match?(name)
        end

        def tree_problem(dir)
          return "link" if dir.lstat.symlink?

          count = 0
          scanned = 0
          walk(dir) do |path, stat|
            return "too_large" if (count += 1) > MAX_ENTRIES
            return "link" if stat.symlink?
            return "special" unless stat.file? || stat.directory?
            return "foreign" unless owned?(stat)
            return "gems" if stat.file? && GEM_FILES.match?(path.basename.to_s)

            if stat.file? && path.extname == ".rb"
              return "too_large" if (scanned += stat.size) > MAX_SCANNED_BYTES
              return "gems" if GEM_CODE.match?(path.binread.force_encoding(Encoding::BINARY))
            end
          end
          real_inside?(dir) ? nil : "link"
        end

        # Depth first, by lstat, never into a link.
        def walk(dir, &block)
          stat = dir.lstat
          yield dir, stat
          return unless stat.directory?

          dir.children.sort.each { walk(it, &block) }
        end

        def layout_problem(dir, name)
          return "manifest_missing" unless dir.join(MANIFEST).file?

          "engine_missing" unless dir.join("lib", name, "engine.rb").file?
        end

        # Its owner's, and writable by no one else: never by the world, and by the group only when the group is the
        # user's own private one.
        def owned?(stat)
          stat.uid == @uid && (stat.mode & 0o002).zero? && ((stat.mode & 0o020).zero? || (@private_gid && stat.gid == @private_gid))
        end

        # The extension's real path is inside the folder's real path: the last word against a link anywhere above it.
        def real_inside?(dir)
          dir.realpath.to_s.start_with?("#{root.realpath}/")
        rescue SystemCallError
          false
        end
    end
  end
end
