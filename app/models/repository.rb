# A local git repository Brain fetches, never pulls, merges or pushes (G-04), with the last commit it has seen.
# Whether the path is a real clone is the git_repos extension's check; here it only has to be a plausible one.
class Repository < ApplicationRecord
  COMMIT = /\A\h{40}(?:\h{24})?\z/

  validates :path, presence: true, uniqueness: true
  validates :last_commit_seen, format: { with: COMMIT }, allow_nil: true
  validate :path_is_a_folder_of_its_own

  # The folder's own name: what a screen shows, as a path is never shown (L-07).
  def name
    File.basename(path)
  end

  private
    def path_is_a_folder_of_its_own
      if path.present?
        pathname = Pathname.new(path)
        errors.add(:path, :invalid) unless pathname.absolute? && !pathname.root? && pathname.cleanpath != Pathname.new(Dir.home)
      end
    end
end
