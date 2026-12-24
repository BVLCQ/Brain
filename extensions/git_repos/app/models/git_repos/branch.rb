module GitRepos
  # The branch a fetch reads: the remote's default branch (`origin/HEAD`, which `origin/main` is for most), where merged
  # work lands whatever branch the work tree sits on, so switching the work tree never changes what is new; then the
  # current branch's upstream, then HEAD, for a repository whose remote names no default. Its tip is nil in a repository
  # with no commits yet. `default` says the read was the remote's default branch — what makes a commit a hard signal
  # (G-07, P4-09 part B). The current branch and how far it is from its upstream are for the snapshot's header.
  Branch = Data.define(:name, :local, :upstream, :tip, :ahead, :behind, :default) do
    def self.read(git)
      local = answer(git, "symbolic-ref", "--quiet", "--short", "HEAD")
      upstream = answer(git, "rev-parse", "--symbolic-full-name", "@{upstream}")
      default = answer(git, "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD")
      ref = default || upstream || "HEAD"
      tip = answer(git, "rev-parse", "--verify", "--quiet", "--end-of-options", "#{ref}^{commit}")
      ahead, behind = (answer(git, "rev-list", "--left-right", "--count", "HEAD...#{upstream}").to_s.split.map(&:to_i) if upstream && tip)

      new(name: ref.delete_prefix("refs/remotes/").delete_prefix("refs/heads/"), local:, upstream: upstream&.delete_prefix("refs/remotes/"),
        tip:, ahead:, behind:, default: default.present?)
    end

    # What git answers on its first line, shown safely, or nil when it fails or answers nothing.
    def self.answer(git, *args)
      Text.line(git.call(*args).lines.first).presence
    rescue Git::Failed
      nil
    end
  end
end
