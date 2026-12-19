module GitRepos
  # The official `git_repos` extension (G-04, N-02, spec/07 §7): the fetch of the repositories on Repositórios, through
  # the public extension API only (spec/11 §4).
  class Engine < ::Rails::Engine
    isolate_namespace GitRepos

    def self.register_points(ext)
      ext.command "git_repos.fetch", summary: "git_repos.commands.fetch", kind: "fact", irreversible: "git_repos.commands.irreversible.fetch"
      ext.routine :fetch, with: "GitRepos::Fetch", command: "git_repos.fetch"
    end
  end
end
