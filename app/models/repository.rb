# A local git repository Brain fetches, never pulls, merges or pushes (G-04), with the last commit it has seen. The
# owner adds one by its folder and takes it away on Repositórios; the folder must be a clone or a worktree of its own,
# never the home folder, the disk's root, Brain's own folders or a folder that holds them (Brain 2's
# watch._guard_github_path, watch.py:436-509). The screen shows the folder's name, never its path (L-07).
class Repository < ApplicationRecord
  include Eventable, Refusable

  COMMIT = /\A\h{40}(?:\h{24})?\z/

  acts :added, as: :owner_act, undo: ->(_event, prov: nil, source: nil, **) { remove(prov:, source:) }
  acts :removed, as: :owner_act, undo: ->(event, prov: nil, source: nil, **) { add(path: event.particulars["path"], prov:, source:) }

  validates :path, presence: true, uniqueness: true
  validates :last_commit_seen, format: { with: COMMIT }, allow_nil: true
  validate :path_is_a_folder_of_its_own

  class << self
    # Follows the clone at `path` (`~` is the owner's home): it must exist and be a git work tree, and be none of the
    # folders Brain never reads as a repository. A refusal never repeats the path (L-07).
    def add(path:, prov: nil, source: nil)
      require_owner_gate(:added, :owner_only)
      folder = resolve(path)
      raise refusal(:added, :path_taken, field: :path, name: folder.basename.to_s) if exists?(path: folder.to_s)

      transaction do
        repository = create!(path: folder.to_s)
        repository.track_event :added, prov:, source:, particulars: { name: repository.name }
        repository
      end
    end

    # The folders Brain itself lives in: its checkout and its data folder, read through their links as the folder asked
    # for is (macOS's /tmp is /private/tmp).
    def own_folders
      [ Rails.root, ENV["BRAIN_DATA_DIR"].presence ].compact.map { real(it) }
    end

    private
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
        raise refusal(:added, :path_not_a_clone, field: :path) unless folder.directory? && folder.join(".git").exist?

        folder
      rescue ArgumentError, SystemCallError
        raise refusal(:added, :path_not_a_clone, field: :path)
      end

      def refuse_forbidden(folder)
        home = real(Dir.home)
        why = if folder.root? then :root
        elsif folder == home then :home
        elsif own_folders.any? { |own| folder == own || own.to_s.start_with?("#{folder}/") || folder.to_s.start_with?("#{own}/") } then :brain
        end
        raise refusal(:added, :path_forbidden, field: :path, why: I18n.t(why, scope: "repositories.refusals.why")) if why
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
