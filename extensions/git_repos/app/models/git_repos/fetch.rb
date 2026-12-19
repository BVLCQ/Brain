module GitRepos
  # The fetch (G-04; Brain 2's `repos pull`, repos.py): every repository on Repositórios, each on its own, so one that
  # fails never stops the others. Auto-sync's step 2 runs it, and `brain_sources.repos_fetch` on demand; the Core runs it
  # as this extension, inside `git_repos.fetch`. Its answer is each repository's outcome.
  class Fetch
    def self.call
      new.call
    end

    def call
      repositories = Brain::Extensions::Repositories.all
      readings = repositories.map { Reading.new(it, key: key_for(it, repositories)).call }

      { "repositories" => readings }
    end

    private
      # The snapshot's stable key, in a namespace of its own so it never meets a Fontes source's key: the folder's name,
      # with the repository's id when two followed folders share it.
      def key_for(repository, repositories)
        name = repositories.count { it.name == repository.name } > 1 ? "#{repository.name}-#{repository.id}" : repository.name
        "git_repos-#{name}"
      end
  end
end
