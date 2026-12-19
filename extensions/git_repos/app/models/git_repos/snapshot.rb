module GitRepos
  # The text a fetch keeps (Brain 2's repos.py:226-280): a header with the repository, its remote (with no credential),
  # the branch read and how many commits; then each new commit with its author, date, refs, files and body. A full read
  # adds the file tree and the repository's documents (the README first), and lists the history. Everything taken from
  # git is the committers' text, shown escaped (Text). The repository's folder is never written, only its name (L-07).
  class Snapshot
    def initialize(repository, git, branch:, commits:, full:, how:, fetch_error:, more:)
      @repository, @git, @branch, @commits, @full, @how, @fetch_error, @more = repository, git, branch, commits, full, how, fetch_error, more
    end

    def to_s
      [ header, *(@full ? [ tree, documents, history ] : @commits.map { commit(it, "##") }) ].compact.join("\n\n") + "\n"
    end

    private
      def header
        lines = [ "# #{t(@full ? "title_full" : "title", name: @repository.name)}", "", "_pull: #{Time.current.iso8601}", "",
          "- #{t("read", how: t("how.#{@how}"))} · #{@fetch_error ? t("fetch_failed") : t("fetch_ok")}",
          "- #{t("repository", name: @repository.name)}", "- #{t("remote", remote: remote)}", "- #{t("branch_read", name: @branch.name)}",
          "- #{branch_line}",
          "- #{t("commits", count: @commits.size)}#{" #{t("more", count: @commits.size)}" if @more}" ]
        lines << "- #{t("fetch_error", error: @fetch_error)}" if @fetch_error
        lines.join("\n")
      end

      # The remote's address with no credential in it; one on this machine (a folder) by its name alone, as a folder of
      # the owner's is never written (L-07).
      def remote
        url = Text.secretless(Text.line(@git.call("remote", "get-url", "origin")))
        local = url.start_with?("file://") || url.match?(%r{\A[a-z]:[\\/]}i) || !url.match?(%r{\A[a-z][a-z0-9+.-]*://|\A[^/]+:}i)
        (local ? File.basename(url.delete_prefix("file://").tr("\\", "/")) : url).presence || "—"
      rescue Git::Failed
        "—"
      end

      def branch_line
        if @branch.upstream
          t("branch_upstream", local: @branch.local || "HEAD", upstream: @branch.upstream, behind: @branch.behind.to_i, ahead: @branch.ahead.to_i)
        else
          t("branch", local: @branch.local || "HEAD")
        end
      end

      def commit(commit, level)
        lines = [ "#{level} #{commit.short} — #{commit.subject}", "- #{t("author", author: commit.author, email: commit.email, at: commit.at)}#{" · #{t("refs", refs: commit.refs)}" if commit.refs.present?}" ]
        lines << "- #{t("files", count: commit.files.size, files: commit.files.first(Reading::FILES_PER_COMMIT).map { it.join(" ") }.join(" · "))}" if commit.files.any?
        lines.concat(commit.body.map { "> #{it}" })
        lines.join("\n")
      end

      def tree
        names = entries.map(&:last)
        shown = names.first(Reading::TREE_ENTRIES).map { "- #{Text.shown(it)}" }
        [ "## #{t("tree", ref: @branch.name, count: names.size)}", *shown ].join("\n")
      end

      # The repository's documents at the tip, the README first, each cut at DOC_LINES and all at DOCS_LINES.
      def documents
        left = Reading::DOCS_LINES
        docs = entries.select { |size, name| size <= Reading::DOC_BYTES && document?(name) }.sort_by { |_, name| [ readme?(name) ? 0 : 1, name.count("/"), name ] }
        shown = []
        docs.each do |_, name|
          break if left <= 0

          text = @git.call("cat-file", "blob", "#{@branch.tip}:#{name}")
          next if text.include?("\0")

          lines = text.split("\n").first([ Reading::DOC_LINES, left ].min).map { Text.shown(it.chomp("\r")).first(Reading::LINE_LIMIT).gsub("````", "` ` ` `") }
          left -= lines.size
          shown << "### #{Text.shown(name)}\n\n````\n#{lines.join("\n")}\n````"
        end
        [ "## #{t("documents", count: shown.size)}", *shown ].join("\n\n")
      end

      def history
        [ "## #{t(@more ? "history_capped" : "history", count: @commits.size)}", *@commits.map { commit(it, "###") } ].join("\n\n")
      end

      # Each blob at the tip as [size, name], names as git stores them (bytes).
      def entries
        @entries ||= @git.call("ls-tree", "-r", "-z", "-l", "--end-of-options", @branch.tip).split("\0").filter_map do |entry|
          meta, name = entry.split("\t", 2)
          _mode, type, _sha, size = meta.to_s.split
          [ size.to_i, name ] if type == "blob" && name
        end
      end

      def document?(name)
        Reading::DOC_EXTENSIONS.include?(File.extname(name.to_s).downcase) || readme?(name)
      end

      def readme?(name)
        File.basename(name.to_s).downcase.start_with?("readme")
      end

      def t(key, **values)
        I18n.t(key, scope: "git_repos.snapshot", **values)
      end
  end
end
