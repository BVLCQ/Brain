module GitRepos
  # The official `git_repos` extension (G-04, N-02, spec/07 §7): the fetch of the repositories on Repositórios, through
  # the public extension API only (spec/11 §4).
  class Engine < ::Rails::Engine
    isolate_namespace GitRepos

    def self.register_points(ext)
      ext.command "git_repos.fetch", summary: "git_repos.commands.fetch", kind: "fact", irreversible: "git_repos.commands.irreversible.fetch"
      ext.routine :fetch, with: "GitRepos::Fetch", command: "git_repos.fetch"
      # Read by the fetch, not by an agent: no read tools, and a repository with nothing new leaves no trace.
      ext.source_kind "github", label: "git_repos.sources.github.label", target_hint: "git_repos.sources.github.target_hint",
        sample: "git_repos.sources.github.sample", signal: "pr_merged", on_change: true, quiet: true
    end
  end
end
