# Real git repositories for the fetch's tests (P4-07 part B), in temporary folders only, never one of the owner's: a bare
# repository stands in for the remote, so a fetch really runs and reaches no network. A test points HOME at a temporary
# folder too, so neither these commands nor the fetch read the machine's own git settings.
module GitFixtures
  AUTHOR = { "GIT_AUTHOR_NAME" => "heitor-demo", "GIT_AUTHOR_EMAIL" => "heitor-demo@forno.example",
    "GIT_COMMITTER_NAME" => "heitor-demo", "GIT_COMMITTER_EMAIL" => "heitor-demo@forno.example" }.freeze
  SETTINGS = %w[ -c init.defaultBranch=main -c commit.gpgsign=false -c tag.gpgsign=false -c protocol.file.allow=always ].freeze

  # The home these commands run in: a temporary one of their own, whatever HOME the test set, so the machine's git
  # settings never shape a fixture.
  HOME = Dir.mktmpdir("casa-git-demo").freeze
  ENVIRONMENT = { "HOME" => HOME, "GIT_CONFIG_NOSYSTEM" => "1", "GIT_TERMINAL_PROMPT" => "0", **AUTHOR }.freeze

  # git in `dir` as the bakery's baker, failing the test when git fails; answers what it printed.
  def git!(dir, *args)
    out, status = Open3.capture2e(ENVIRONMENT, "git", *SETTINGS, "-C", dir.to_s, *args.map(&:to_s))
    raise "git #{args.first} failed: #{out}" unless status.success?

    out
  end

  # A bare remote with one commit (a README and a recipe), and a clone of it at `folder`. Answers the remote's folder.
  def remote_with_clone(folder, readme: "# Forno & Farinha\n\nO site da padaria.\n")
    remote = File.join(File.realpath(Dir.mktmpdir("remoto-demo")), "#{File.basename(folder)}.git")
    git!(Dir.tmpdir, "init", "--bare", remote)
    seed = File.join(File.realpath(Dir.mktmpdir("semente-demo")), "seed")
    git!(Dir.tmpdir, "clone", "--quiet", remote, seed)
    commit!(seed, { "README.md" => readme, "receitas/pao.md" => "Farinha, água, sal e fermento.\n" }, "Primeira versão do site")
    git!(seed, "push", "--quiet", "origin", "HEAD:main")
    FileUtils.mkdir_p(File.dirname(folder))
    git!(Dir.tmpdir, "clone", "--quiet", remote, folder)
    remote
  end

  # A commit on the remote, made from a clone of its own, as someone else pushing. Answers the commit's sha.
  def push_to(remote, files, message)
    work = File.join(File.realpath(Dir.mktmpdir("outro-clone-demo")), "work")
    git!(Dir.tmpdir, "clone", "--quiet", remote, work)
    commit!(work, files, message)
    git!(work, "push", "--quiet", "origin", "HEAD:main")
    git!(work, "rev-parse", "HEAD").strip
  end

  # A commit of these files. A name that is no UTF-8 goes in through the index alone, as some disks (macOS's) refuse
  # it as a file's name.
  def commit!(dir, files, message)
    files.each do |name, content|
      if name.dup.force_encoding(Encoding::UTF_8).valid_encoding?
        File.join(dir, name).then { FileUtils.mkdir_p(File.dirname(it)); File.binwrite(it, content) }
        git!(dir, "add", "--", name)
      else
        blob, status = Open3.capture2(ENVIRONMENT, "git", "-C", dir.to_s, "hash-object", "-w", "--stdin", stdin_data: content)
        raise "git hash-object failed" unless status.success?

        git!(dir, "update-index", "--add", "--cacheinfo", "100644,#{blob.strip},#{name}")
      end
    end
    git!(dir, "commit", "--quiet", "-m", message)
  end
end
