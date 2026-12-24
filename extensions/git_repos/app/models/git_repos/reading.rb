module GitRepos
  # One repository's fetch (Brain 2's repos.py:283-321), in order:
  # 1. the folders are judged before anything is fetched: the work tree, its git folder and the common git folder of a
  #    worktree, as git itself resolves them, must be none Brain never reads (the rule Repositórios applies when a folder
  #    is added, here at every fetch, so a row added before it, or a `.git` that points somewhere else, is judged too);
  # 2. `git fetch` brings the remotes' news; a failed fetch is not fatal, and the read goes on with what is local;
  # 3. the branch read is origin/HEAD first, then the current branch's upstream, then HEAD (ADR-0019 item 8);
  # 4. its tip equal to the last commit seen is a read with nothing new; otherwise the new commits are those reachable
  #    from the tip and not from the last commit seen, and a first read, or one whose last commit is gone (a force-push),
  #    reads the whole repository;
  # 5. the snapshot keeps the read (G-02), and the repository records the tip and the new commits.
  class Reading
    # Brain 2's repos.py:30-37.
    INCREMENTAL_COMMITS = 200
    FULL_COMMITS = 500
    FILES_PER_COMMIT = 25
    BODY_LINES = 15
    TREE_ENTRIES = 1_000
    DOC_LINES = 400
    DOCS_LINES = 6_000
    DOC_BYTES = 512 * 1024
    DOC_EXTENSIONS = %w[ .md .markdown .txt .rst .adoc ].freeze
    # The longest line kept of a subject, a body or a document (a minified file is one line).
    LINE_LIMIT = 1_000

    Commit = Data.define(:sha, :short, :author, :email, :at, :refs, :subject, :body, :files) do
      def listed
        { sha:, subject:, author:, at: }
      end
    end

    class Refused < StandardError; end

    def initialize(repository, key:)
      @repository = repository
      @key = key
      @git = Git.new(repository.path)
    end

    def call
      judge_folders
      fetch_error = fetch
      branch = Branch.read(@git)
      return outcome("sem_novidade", fetch_error:, empty: true) unless branch.tip
      return outcome("sem_novidade", fetch_error:) if branch.tip == @repository.last_commit_seen

      # A branch whose last commit seen is gone (a force-push), or that went back to an older one, has nothing new
      # since it: it is read whole again, as on the first read.
      commits = seen_commit? ? log(branch.tip, "^#{@repository.last_commit_seen}", limit: INCREMENTAL_COMMITS + 1) : []
      full = commits.empty?
      how = if !full then :since_last elsif @repository.last_commit_seen then :rewritten else :first end
      limit = full ? FULL_COMMITS : INCREMENTAL_COMMITS
      read = full ? log(branch.tip, limit: FULL_COMMITS + 1) : commits
      shown = read.first(limit)
      shown = shown.map { with_files(it) } unless full

      snapshot = Snapshot.new(@repository, @git, branch:, commits: shown, full:, how:, fetch_error:, more: read.size > limit)
      saved = Brain::Extensions.snapshot(key: @key, prefix: "github", content: snapshot.to_s)
      Brain::Extensions::Repositories.fetched(@repository.id, commit: branch.tip, branch: branch.name, snapshot: saved[:code], full:,
        commits: shown.map(&:listed), more: read.size > limit, default: branch.default)

      outcome("novidades", fetch_error:, commits: shown.size, full:, snapshot: saved[:code])
    rescue Git::Failed, Refused => error
      outcome("falhou", error: error.message)
    # A snapshot over the limit, or any other Core refusal of this repository's write, fails this repository only.
    rescue Brain::Extensions::Refused => error
      outcome("falhou", error: error.message)
    rescue SystemCallError
      outcome("falhou", error: I18n.t("git_repos.errors.folder_gone"))
    end

    private
      def judge_folders
        raise Refused, I18n.t("git_repos.errors.folder_gone") unless File.directory?(@repository.path)
        refuse_forbidden(@repository.path)

        paths = @git.call("rev-parse", "--path-format=absolute", "--show-toplevel", "--absolute-git-dir", "--git-common-dir")
          .force_encoding(Encoding::UTF_8).split("\n")
        raise Refused, I18n.t("git_repos.errors.not_a_work_tree") unless paths.size == 3 && same_folder?(paths.first, @repository.path)

        paths.each { refuse_forbidden(it) }
      end

      def refuse_forbidden(path)
        if (why = Brain::Extensions::Repositories.forbidden(path))
          raise Refused, I18n.t("git_repos.errors.forbidden", why:)
        end
      end

      def same_folder?(path, other)
        File.realpath(path) == File.realpath(other)
      rescue SystemCallError
        false
      end

      # The remotes' news, or why it could not come (the read goes on with what is local).
      def fetch
        @git.call("fetch", "--all", "--prune", "--tags", "--quiet", timeout: Git::LONG_TIMEOUT)
        nil
      rescue Git::Failed => error
        error.message
      end

      def seen_commit?
        @repository.last_commit_seen.present? && @git.succeeds?("cat-file", "-e", "#{@repository.last_commit_seen}^{commit}")
      end

      # The commits of the range, newest first, each with its author, date, refs, subject and body.
      def log(*range, limit:)
        format = %w[ %H %h %an %ae %aI %D %s %b ].join("%x1f")
        output = @git.call("log", "-z", "--format=#{format}", "--max-count=#{limit}", "--end-of-options", *range, timeout: Git::LONG_TIMEOUT)

        output.split("\0").filter_map do |record|
          sha, short, author, email, at, refs, subject, body = record.split("\x1f", 8)
          next unless sha&.match?(/\A\h{40}(?:\h{24})?\z/)

          Commit.new(sha:, short: short.to_s, author: Text.line(author).first(200), email: Text.line(email).first(200), at: at.to_s.strip,
            refs: Text.line(refs).first(LINE_LIMIT), subject: Text.line(subject).first(LINE_LIMIT),
            body: body.to_s.split("\n").first(BODY_LINES * 4).map { Text.line(it).first(LINE_LIMIT) }.reject(&:empty?).first(BODY_LINES), files: [])
        end
      end

      # The files a commit changed, at most FILES_PER_COMMIT, each with its status (`M`, `A`, `D`, `R100`).
      def with_files(commit)
        tokens = @git.call("diff-tree", "--no-commit-id", "--name-status", "-r", "-z", "--root", commit.sha).split("\0")
        files = []
        while (status = tokens.shift)
          names = status.start_with?("R", "C") ? tokens.shift(2) : tokens.shift(1)
          files << [ status[0], names.map { Text.shown(it) }.join(" → ") ]
        end

        commit.with(files:)
      end

      def outcome(outcome, fetch_error: nil, error: nil, commits: 0, full: false, snapshot: nil, empty: false)
        { "name" => @repository.name, "outcome" => outcome, "commits" => commits, "full" => full, "snapshot" => snapshot,
          "fetched" => error.nil? && fetch_error.nil?, "fetch_error" => fetch_error, "empty" => empty, "error" => error }
      end
  end
end
