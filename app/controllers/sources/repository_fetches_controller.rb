# The repositories' fetch (G-04, spec/07 §7, `brain_sources.repos_fetch`; Brain 2's `repos pull`): Brain fetches every
# repository on Repositórios, never pulling, merging or pushing, keeps a snapshot of each one's new commits, and says
# how each went. The fetch is the `git_repos` extension's (N-02), which the Core runs as that extension (ADR-0019 item
# 7); while it is off, nothing is fetched. Any presence asks for it, Auto-sync above all; a token that only reads is
# refused, as the fetch writes.
class Sources::RepositoryFetchesController < ApplicationController
  include JsonOnly

  EXTENSION = "git_repos"

  command "sources.repos_fetch", on: :create, kind: :fact, owner_word: "fetches the repositories he follows, and follows none", irreversible: true, ui: false, params: {}, example: {}

  def create
    unless Brain::Extensions.on?(EXTENSION)
      raise Brain::Error::Validation.new(t("sources.refusals.fetch_off", action: "repository_fetched", extension: EXTENSION), field: "extension")
    end

    @readings = Brain::Extensions.routine(EXTENSION, :fetch).fetch("repositories")
  end
end
