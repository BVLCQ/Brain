# A local git repository Brain fetches, never pulls, merges or pushes (G-04), with the last commit it has seen. The
# owner adds one by its folder and takes it away on Repositórios; the folder must be a clone or a worktree of its own,
# never the home folder, the disk's root, Brain's own folders or a folder that holds them (Brain 2's
# watch._guard_github_path, watch.py:436-509), nor one of the machine's own folders or the home's hidden ones, where
# settings and secrets live (spec/07 §7). The screen shows the folder's name, never its path (L-07).
class Repository < ApplicationRecord
  include Eventable, Refusable

  COMMIT = /\A\h{40}(?:\h{24})?\z/
  # The machine's own folders, never a repository Brain reads (spec/07 §7: "sensitive directories"): Linux's and macOS's,
  # and Windows' (N-10), whose drive letter and case never matter. macOS's /etc and /var are links into /private, so each
  # is here by both names, and the rule is the same list on every machine.
  SYSTEM_FOLDERS = [ *%w[ /bin /boot /dev /lib /lib64 /proc /root /run /sbin /sys /usr /Library /System ],
    *%w[ /etc /var/db /var/log /var/mail /var/root /var/spool ].flat_map { [ it, "/private#{it}" ] } ].freeze
  WINDOWS_FOLDERS = [ "Windows", "Program Files", "Program Files (x86)", "ProgramData" ].freeze
  WINDOWS_DRIVE = %r{\A[A-Za-z]:/}
  # A folder of the owner's home Brain never reads: its settings and secrets live in the hidden folders (`~/.ssh`,
  # `~/.gnupg`, `~/.password-store`, `~/.config`, where Brain's tokens are), in macOS's Library and in Windows' AppData.
  # The case never matters: macOS's and Windows' disks ignore it.
  HOME_PRIVATE = /\A(?:\.[^\/]+|Library|AppData)(?:\/|\z)/i
  # How a worktree's `.git` file points at its repository.
  WORKTREE_POINTER = /\Agitdir: \S/
  # The most commits a fetch's event lists: the snapshot keeps the rest (Brain 2's repos.py read 200 at a time).
  COMMITS_LISTED = 200

  acts :added, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }
  acts :removed, as: :owner_act, brings_back: true, undo: ->(event, prov: nil, source: nil, **) { restore(event, prov:, source:) }
  # A fetch's news: what git brought, never undone (the next fetch counts from it).
  acts :fetched, as: :fact

  validates :path, presence: true, uniqueness: true
  validates :last_commit_seen, format: { with: COMMIT }, allow_nil: true
  validate :path_is_a_folder_of_its_own

  class << self
    # Follows the clone at `path` (`~` is the owner's home): it must exist and be a git work tree, and be none of the
    # folders Brain never reads as a repository. A refusal never repeats the path (L-07).
    def add(path:, prov: nil, source: nil)
      require_owner_gate(:added, :owner_only)
      follow(path, prov:, source:)
    end

    # The folders Brain itself lives in: its checkout and its data folder, read through their links as the folder asked
    # for is (macOS's /tmp is /private/tmp).
    def own_folders
      [ Rails.root, ENV["BRAIN_DATA_DIR"].presence ].compact.map { real(it) }
    end

    # Why Brain never reads a repository in `folder` (`:root`, `:home`, `:brain` or `:private`), or nil when it may. The
    # folder is judged as given: the caller reads it through its links first. `home` and `own` are the machine's unless
    # a check of another machine's folders (Windows') names them.
    def forbidden_reason(folder, home: real(Dir.home), own: own_folders)
      folder = Pathname(folder.to_s.tr("\\", "/")).cleanpath

      if folder.root? || folder.to_s.match?(%r{\A[A-Za-z]:/?\z}) then :root
      elsif same?(folder, home) then :home
      elsif own.any? { |brain| same?(folder, brain) || inside?(brain, folder) || inside?(folder, brain) } then :brain
      elsif private_folder?(folder, Pathname(home.to_s.tr("\\", "/"))) then :private
      end
    end

    # The words of a forbidden folder's reason, never naming the folder (L-07), or nil.
    def forbidden_why(folder)
      forbidden_reason(folder)&.then { I18n.t(it, scope: "repositories.refusals.why") }
    end

    private
      def follow(path, prov:, source:, id: nil)
        folder = resolve(path)
        raise refusal(:added, :path_taken, field: :path, name: folder.basename.to_s) if exists?(path: folder.to_s)

        transaction do
          repository = create!(id:, path: folder.to_s)
          repository.track_event :added, prov:, source:, particulars: { name: repository.name }
          repository
        end
      end

      # A removed repository, undone: followed again if the folder is still a clone, on its own row (ids are never reused,
      # AUTOINCREMENT), so its earlier events still reach it.
      def restore(event, prov: nil, source: nil)
        require_owner_gate(:added, :owner_only)
        follow(event.particulars["path"], id: event.eventable_id, prov:, source:)
      end

      # A folder as the one asked for is read: expanded, and through its links when it exists.
      def real(path)
        Pathname(path).expand_path.then { it.exist? ? it.realpath : it }
      end

      def resolve(path)
        text = path.to_s.strip
        raise refusal(:added, :path_blank, field: :path) if text.empty? || text.match?(/[[:cntrl:]  ]/)

        folder = Pathname(File.expand_path(text)).cleanpath
        folder = folder.realpath if folder.exist?
        refuse_forbidden(folder)
        raise refusal(:added, :path_not_a_clone, field: :path) unless folder.directory? && clone?(folder)

        folder
      rescue ArgumentError, SystemCallError
        raise refusal(:added, :path_not_a_clone, field: :path)
      end

      def refuse_forbidden(folder)
        if (why = forbidden_why(folder))
          raise refusal(:added, :path_forbidden, field: :path, why:)
        end
      end

      # One of the machine's own folders, or a hidden folder of the home (or macOS's Library, or Windows' AppData), or a
      # folder inside one; the case never matters, so a folder typed in another case is refused too.
      def private_folder?(folder, home)
        system_folders(folder).any? { same?(folder, it) || inside?(folder, it) } ||
          (inside?(folder, home) && HOME_PRIVATE.match?(folder.to_s[home.to_s.chomp("/").size + 1..].to_s))
      end

      # Unix's folders, read through their links (macOS's /etc is /private/etc); Windows' on the folder's own drive.
      def system_folders(folder)
        if (drive = folder.to_s[WINDOWS_DRIVE])
          WINDOWS_FOLDERS.map { Pathname("#{drive}#{it}") }
        else
          SYSTEM_FOLDERS.flat_map { [ Pathname(it), real(it) ] }.uniq
        end
      end

      def same?(folder, other)
        folder.to_s.chomp("/").casecmp?(other.to_s.chomp("/"))
      end

      def inside?(folder, other)
        folder.to_s.downcase.start_with?("#{other.to_s.chomp("/").downcase}/")
      end

      # A clone's work tree, whose `.git` folder has its HEAD, or a worktree's, whose `.git` file points at its repository.
      def clone?(folder)
        git = folder.join(".git")

        if git.directory?
          git.join("HEAD").file?
        elsif git.file?
          WORKTREE_POINTER.match?(git.read(200).to_s)
        end
      end
  end

  # The folder's own name: what a screen shows, as a path is never shown (L-07).
  def name
    File.basename(path)
  end

  # The owner stops following it. Its undo follows it again, if the folder is still a clone: the event keeps the path for
  # that alone, and the activity drawer never shows it (ActivitiesHelper::HIDDEN_PARTICULARS, ADR-0017 item 7).
  # A restore's own step takes one off too, when he had (Backup::Restore::Closing).
  def remove(prov: nil, source: nil)
    require_owner_gate(:removed, :owner_only) unless Current.voice == "system"

    transaction do
      track_event :removed, prov:, source:, particulars: { name:, path: }
      destroy!
    end
  end

  # The commits one chunk's transaction closes and advances the cursor over (see #record_fetch). At the measured 27 ms
  # a close, 24 commits hold SQLite's write lock for at most ~0.7 s, inside the 5 s a concurrent request waits before
  # SQLITE_BUSY; a test narrows it to walk the chunking with few commits.
  WATCH_CHUNK = 24

  # What a fetch brought (G-04; Brain 2's `repos pull`): the branch's new tip, the snapshot that keeps the read (G-02),
  # and, when the read starts at the last commit seen, the new commits on the branch, newest first. The event lists
  # them (sha, subject, author, when), at most COMMITS_LISTED, so a watcher reads them from it (P4-09 part B); a full
  # read (the first, or one whose last commit is gone) lists none, as nothing in it is new since a commit Brain saw.
  # `default` says the branch read was the remote's default — the watcher acts on these commits alone. Their text is
  # the commits' authors', untrusted: one plain line each, capped.
  #
  # The read closes in chunks (P4-09b): each chunk records its slice in an event of its own, advances the cursor to its
  # last commit and lets the watcher act on it, all in one transaction of its own — no chunk holds the write lock for
  # more than about a second, and a crash after a chunk loses nothing already closed: the next fetch starts at that
  # chunk's cursor and closes the rest, once.
  def record_fetch(commit:, branch:, snapshot:, full:, commits: [], more: false, default: false)
    raise ArgumentError, "a fetch records the commit it reached" unless COMMIT.match?(commit.to_s)
    raise ArgumentError, "a fetch records the snapshot it saved" if snapshot.blank?
    # A second fetch of the same tip records nothing, its cursor already there.
    return nil if last_commit_seen == commit

    listed = full ? [] : commits.first(COMMITS_LISTED).map { listed_commit(it) }
    ordered = listed.reverse # oldest first: the cursor advances commit by commit, so a chunk's from is the last good tip
    slices = ordered.each_slice(watch_chunk_size).to_a
    last = nil

    slices.each_with_index do |slice, i|
      transaction do
        lock!
        # The last chunk sets the cursor at the read's tip, even when the cap cut the list short: the fetch reached it.
        tip = i == slices.size - 1 ? commit : slice.last["sha"]
        next if last_commit_seen == tip

        last = track_event :fetched, prov: "observado", source: snapshot,
          particulars: { name:, branch: plain(branch, 200), from: last_commit_seen, to: tip, full: full == true,
            # The event lists its commits newest first, as a read always did; the slice is walked oldest first for the cursor.
            commits: slice.reverse, more: !full && (more == true || commits.size > listed.size), default: default == true }
        update!(last_commit_seen: tip)
        Watchers::Commits.watch(last)
      end
    end

    # A whole read lists no commits: one event stands for it, the cursor at the tip, with nothing for the watcher.
    if last.nil? && last_commit_seen != commit
      transaction do
        lock!
        unless last_commit_seen == commit
          last = track_event :fetched, prov: "observado", source: snapshot,
            particulars: { name:, branch: plain(branch, 200), from: last_commit_seen, to: commit, full: full == true,
              commits: [], more: false, default: default == true }
          update!(last_commit_seen: commit)
        end
      end
    end

    last
  end

  # The commits one chunk's transaction closes (WATCH_CHUNK); a test narrows it to walk the chunking with few commits.
  def watch_chunk_size = WATCH_CHUNK

  private
    def listed_commit(commit)
      commit = commit.to_h.stringify_keys
      raise ArgumentError, "a listed commit has its full sha" unless COMMIT.match?(commit["sha"].to_s)

      { "sha" => commit["sha"], "subject" => plain(commit["subject"], 200), "author" => plain(commit["author"], 100),
        "at" => iso_time(commit["at"]) }
    end

    def iso_time(value)
      Time.iso8601(value.to_s).iso8601
    rescue ArgumentError
      nil
    end

    # Untrusted text as one plain line, with no lookup of the codes it names.
    def plain(text, limit)
      AgentText.new(text.to_s, tags: {}).line.truncate(limit)
    end

    def path_is_a_folder_of_its_own
      if path.present?
        pathname = Pathname.new(path)
        errors.add(:path, :invalid) unless pathname.absolute? && !pathname.root? && pathname.cleanpath != Pathname.new(Dir.home)
      end
    end
end
