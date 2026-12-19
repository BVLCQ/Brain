# A local git repository Brain fetches, never pulls, merges or pushes (G-04), with the last commit it has seen. The
# owner adds one by its folder and takes it away on Repositórios; the folder must be a clone or a worktree of its own,
# never the home folder, the disk's root, Brain's own folders or a folder that holds them (Brain 2's
# watch._guard_github_path, watch.py:436-509), nor one of the machine's own folders or the home's hidden ones, where
# settings and secrets live (spec/07 §7). The screen shows the folder's name, never its path (L-07).
class Repository < ApplicationRecord
  include Eventable, Refusable

  COMMIT = /\A\h{40}(?:\h{24})?\z/
  # The machine's own folders, never a repository Brain reads (spec/07 §7: "sensitive directories").
  SYSTEM_FOLDERS = %w[ /bin /boot /dev /etc /proc /sbin /sys /usr /System /private/etc ].freeze
  # A folder of the owner's home Brain never reads: its settings and secrets live in the hidden folders (`~/.ssh`,
  # `~/.gnupg`, `~/.password-store`, `~/.config`, where Brain's tokens are) and in macOS's Library.
  HOME_PRIVATE = /\A(?:\.[^\/]+|Library)(?:\/|\z)/
  # How a worktree's `.git` file points at its repository.
  WORKTREE_POINTER = /\Agitdir: \S/

  acts :added, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }
  acts :removed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { restore(event, prov:, source:) }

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
        home = real(Dir.home)
        why = if folder.root? then :root
        elsif folder == home then :home
        elsif own_folders.any? { |own| folder == own || own.to_s.start_with?("#{folder}/") || folder.to_s.start_with?("#{own}/") } then :brain
        elsif private_folder?(folder, home) then :private
        end
        raise refusal(:added, :path_forbidden, field: :path, why: I18n.t(why, scope: "repositories.refusals.why")) if why
      end

      # One of the machine's own folders, or a hidden folder of the home (or macOS's Library), or a folder inside one.
      def private_folder?(folder, home)
        SYSTEM_FOLDERS.map { real(it) }.uniq.any? { folder == it || folder.to_s.start_with?("#{it}/") } ||
          (folder.to_s.start_with?("#{home}/") && HOME_PRIVATE.match?(folder.relative_path_from(home).to_s))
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
  def remove(prov: nil, source: nil)
    require_owner_gate(:removed, :owner_only)

    transaction do
      track_event :removed, prov:, source:, particulars: { name:, path: }
      destroy!
    end
  end

  private
    def path_is_a_folder_of_its_own
      if path.present?
        pathname = Pathname.new(path)
        errors.add(:path, :invalid) unless pathname.absolute? && !pathname.root? && pathname.cleanpath != Pathname.new(Dir.home)
      end
    end
end
