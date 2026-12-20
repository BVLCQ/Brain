require "test_helper"

# The repositories' fetch (G-04, spec/07 §7, P4-07 part B; Brain 2's test_repos.py): fetch only, never merge, and a
# snapshot of the new commits. Every repository is a real git repository in a temporary folder, its remote a bare one.
class GitRepos::FetchTest < ActiveSupport::TestCase
  include GitFixtures

  setup do
    # The fetch's git reads HOME: a temporary one, so the machine's own git settings stay out.
    @before_home = ENV["HOME"]
    @home = File.realpath(Dir.mktmpdir("casa-demo"))
    ENV["HOME"] = @home
    acting_as(:owner) { Extension.turn_on("git_repos") }
    @folder = File.join(@home, "Github", "forno-site-demo")
    @remote = remote_with_clone(@folder)
    @repository = acting_as(:owner) { Repository.add(path: @folder) }
  end

  teardown do
    ENV["HOME"] = @before_home
  end

  # test_repos.py: the first pull reads the whole repository.
  test "reads the whole repository the first time: its tree, its documents and its history, and records the tip" do
    reading = fetch.sole

    assert_equal [ "novidades", true, true, 1 ], reading.values_at("outcome", "full", "fetched", "commits")
    tip = git!(@folder, "rev-parse", "origin/main").strip
    assert_equal tip, @repository.reload.last_commit_seen

    original = Original.find_by!(code: reading["snapshot"])
    text = snapshot_text(reading)
    assert_includes text, "# Repositório forno-site-demo — leitura completa"
    assert_includes text, "primeira leitura — repositório inteiro"
    assert_includes text, "- receitas/pao.md"
    assert_includes text, "O site da padaria."
    assert_includes text, "Primeira versão do site"
    assert_not_includes text, @home, "the snapshot names the repository, never its folder (L-07)"

    event = Event.where(action: "repository_fetched").sole
    assert_equal [ true, [], nil, tip, "origin/main" ], event.particulars.values_at("full", "commits", "from", "to", "branch")
    assert_equal [ "observado", original.code, "extension", "git_repos" ], [ event.prov, event.source, event.actor_kind, event.actor_name ]
  end

  # test_repos.py: nothing new is no snapshot.
  test "writes nothing when the branch has nothing new" do
    fetch

    assert_no_difference [ "Original.count", "Event.count" ] do
      assert_equal "sem_novidade", fetch.sole["outcome"]
    end
  end

  # test_repos.py: the new commits since the last pull, and only fetch: the work tree and its branch never move.
  test "brings the new commits since the last one seen, newest first, and never merges them" do
    fetch
    head = git!(@folder, "rev-parse", "HEAD").strip
    first = push_to(@remote, { "cardapio.md" => "Pão de queijo\n" }, "Cardápio de Natal (TASK-0146)")
    second = push_to(@remote, { "cardapio.md" => "Pão de queijo\nPanetone\n", "receitas/pao.md" => "" }, "Panetone no cardápio\n\nPedido da marina-demo.")

    reading = fetch.sole

    assert_equal [ "novidades", false, 2 ], reading.values_at("outcome", "full", "commits")
    event = Event.where(action: "repository_fetched").order(:id).last
    assert_equal [ second, first ], event.particulars["commits"].pluck("sha")
    assert_equal [ "Panetone no cardápio", "Cardápio de Natal (TASK-0146)" ], event.particulars["commits"].pluck("subject")
    assert_equal [ "heitor-demo", false ], [ event.particulars["commits"].first["author"], event.particulars["more"] ]
    assert_equal second, @repository.reload.last_commit_seen

    text = snapshot_text(reading)
    assert_includes text, "— commits novos"
    assert_includes text, "arquivos (2): M cardapio.md · M receitas/pao.md"
    assert_includes text, "> Pedido da marina-demo."
    assert_equal head, git!(@folder, "rev-parse", "HEAD").strip, "a fetch never merges"
    assert_not File.exist?(File.join(@folder, "cardapio.md")), "a fetch never touches the work tree"
  end

  # P4-09 part B reads the default branch's commits: what is merged to main, whatever branch the work tree sits on.
  test "follows the remote's default branch while the work tree sits on another, and switching it lists nothing new" do
    git!(@folder, "switch", "--quiet", "-c", "vitrine-demo")
    fetch
    merged = push_to(@remote, { "vitrine.md" => "Vitrine nova\n" }, "Vitrine nova (TASK-0146)")

    reading = fetch.sole

    assert_equal [ "novidades", false ], reading.values_at("outcome", "full")
    assert_equal [ [ merged ], "origin/main" ], Event.where(action: "repository_fetched").order(:id).last.particulars.values_at("commits", "branch").then { [ it[0].pluck("sha"), it[1] ] }
    assert_includes snapshot_text(reading), "branch lido: origin/main"

    git!(@folder, "switch", "--quiet", "main")
    assert_equal "sem_novidade", fetch.sole["outcome"]
    git!(@folder, "switch", "--quiet", "vitrine-demo")
    assert_equal "sem_novidade", fetch.sole["outcome"]
  end

  # test_repos.py: old tips gone (a force-push) read the whole repository again.
  test "reads the whole repository again when the last commit seen is gone" do
    fetch
    @repository.update_columns(last_commit_seen: "f" * 40)

    reading = fetch.sole

    assert_equal [ "novidades", true ], reading.values_at("outcome", "full")
    assert_includes snapshot_text(reading), "o último commit visto sumiu ou o branch voltou atrás"
  end

  test "goes on with what is local when the fetch fails, with no credential in what it keeps" do
    git!(@folder, "remote", "set-url", "origin", "https://usuario-demo:segredo-demo@127.0.0.1:1/forno.git")

    reading = fetch.sole

    assert_equal [ "novidades", false ], reading.values_at("outcome", "fetched")
    assert_match "o git (fetch) falhou", reading["fetch_error"]
    text = snapshot_text(reading)
    assert_includes text, "fetch: falhou (dados locais)"
    assert_includes text, "remoto: https://127.0.0.1:1/forno.git"
    [ text, reading.to_json, Event.last.particulars.to_json ].each { assert_not_includes it, "segredo-demo" }
  end

  test "refuses a worktree whose repository lives in a hidden folder of the home, judged at the fetch, and fetches nothing" do
    secret = File.join(@home, ".dotfiles-demo")
    remote_with_clone(secret)
    worktree = File.join(@home, "Github", "dotfiles-demo-wt")
    git!(secret, "worktree", "add", "--quiet", "-b", "wt", worktree)
    repository = acting_as(:owner) { Repository.add(path: worktree) }

    reading = fetch.find { it["name"] == "dotfiles-demo-wt" }

    assert_equal "falhou", reading["outcome"]
    assert_includes reading["error"], I18n.t("repositories.refusals.why.private")
    assert_not_includes reading["error"], @home
    assert_nil repository.reload.last_commit_seen
    assert_not Event.where(action: "repository_fetched", eventable: repository).exists?
  end

  test "judges again a repository followed before the folder rules, and refuses it" do
    hidden = File.join(@home, ".config", "forno-demo")
    remote_with_clone(hidden)
    old = Repository.create!(path: hidden)

    reading = fetch.find { it["name"] == "forno-demo" }

    assert_equal "falhou", reading["outcome"]
    assert_includes reading["error"], I18n.t("repositories.refusals.why.private")
    assert Repository.exists?(old.id), "a refused repository is reported, never removed"
  end

  test "says a repository with no commits has nothing new, and a folder gone failed, and goes on with the others" do
    empty = File.join(@home, "Github", "vazio-demo").tap { FileUtils.mkdir_p(it) }
    git!(empty, "init", "--quiet")
    acting_as(:owner) { Repository.add(path: empty) }
    gone = File.join(@home, "Github", "sumiu-demo")
    remote_with_clone(gone)
    acting_as(:owner) { Repository.add(path: gone) }
    FileUtils.rm_rf(gone)

    readings = fetch.index_by { it["name"] }

    assert_equal [ "sem_novidade", true ], readings["vazio-demo"].values_at("outcome", "empty")
    assert_equal [ "falhou", I18n.t("git_repos.errors.folder_gone") ], readings["sumiu-demo"].values_at("outcome", "error")
    assert_equal "novidades", readings["forno-site-demo"]["outcome"]
  end

  test "shows names that are no UTF-8 and controls in a subject escaped, and runs none of the repository's hooks" do
    fetch
    hook = File.join(@folder, ".git", "hooks", "reference-transaction")
    File.write(hook, "#!/bin/sh\ntouch \"#{@home}/hook-ran\"\n")
    File.chmod(0o755, hook)
    push_to(@remote, { "nota-\xE9.txt".b => "x\n", "tab\tnome.md" => "y\n" }, "Forno \e[31mvermelho\e[0m pronto")

    reading = fetch.sole

    text = snapshot_text(reading)
    assert_includes text, "nota-\\xe9.txt"
    assert_includes text, "tab\\tnome.md"
    subject = Event.where(action: "repository_fetched").order(:id).last.particulars["commits"].sole["subject"]
    assert_equal "Forno vermelho pronto", subject
    assert_not File.exist?(File.join(@home, "hook-ran")), "a fetch runs no hook of the repository's"
  end

  test "fetches in every presence: the owner's, an agent's, a relayed one and an unattended run" do
    %i[ owner agent relay unattended ].each_with_index do |who, index|
      push_to(@remote, { "dia-#{index}.md" => "fornada #{index}\n" }, "Fornada #{index}")

      assert_equal "novidades", fetch(who).sole["outcome"], who
    end
    assert_equal 4, Event.where(action: "repository_fetched").count
  end

  test "refuses a fetch while the extension is off, or by a caller that is not the extension" do
    acting_as(:owner) { Extension.find_by!(name: "git_repos").turn_off }

    assert_raises(Brain::Extensions::Refused) { fetch }
    error = assert_raises(Brain::Extensions::Refused) do
      acting_as(:owner) { Brain::Extensions::Repositories.fetched(@repository.id, commit: "a" * 40, branch: "main", snapshot: "SRC-0001", full: true) }
    end
    assert_match "git_repos", error.message
    assert_nil @repository.reload.last_commit_seen
  end

  test "lists and judges folders only as git_repos" do
    acting_as(:owner) do
      error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Repositories.all }
      assert_equal :repositories_owner, error.reason
      error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Repositories.forbidden(@folder) }
      assert_equal :repositories_owner, error.reason
    end

    acting_as(:unattended) do
      Brain::Extensions.acting_as("slack") do
        error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Repositories.all }
        assert_equal :repositories_owner, error.reason
        error = assert_raises(Brain::Extensions::Refused) { Brain::Extensions::Repositories.forbidden(@folder) }
        assert_equal :repositories_owner, error.reason
      end

      Brain::Extensions.acting_as("git_repos") do
        assert_equal [ @repository.id ], Brain::Extensions::Repositories.all.map(&:id)
        assert_nil Brain::Extensions::Repositories.forbidden(@folder)
      end
    end
  end

  test "fails a repository whose snapshot is refused, and still fetches the others" do
    other = File.join(@home, "Github", "vitrine-demo")
    remote_with_clone(other)
    second = acting_as(:owner) { Repository.add(path: other) }
    too_long = I18n.t("extensions.refusals.snapshot_too_long", extension: "git_repos", limit: Brain::Extensions::SNAPSHOT_LIMIT)

    with_snapshot_refused_for("git_repos-forno-site-demo") do
      readings = fetch.index_by { it["name"] }

      assert_equal [ "falhou", too_long ], readings["forno-site-demo"].values_at("outcome", "error")
      assert_equal "novidades", readings["vitrine-demo"]["outcome"]
      assert_nil @repository.reload.last_commit_seen
      assert_equal git!(other, "rev-parse", "origin/main").strip, second.reload.last_commit_seen
    end
  end

  test "keeps a snapshot only inside the extension's command, and none past the limit" do
    keep = ->(content) { Brain::Extensions.snapshot(key: "forno-site-demo", content:, prefix: "github") }

    acting_as(:unattended) do
      assert_equal :write_outside_command, assert_raises(Brain::Extensions::Refused) { Brain::Extensions.acting_as("git_repos") { keep.call("x") } }.reason
      Brain::Extensions.acting_as("git_repos") do
        Brain::Extensions.run("git_repos.fetch") do
          assert_equal :snapshot_too_long, assert_raises(Brain::Extensions::Refused) { keep.call("x" * (Brain::Extensions::SNAPSHOT_LIMIT + 1)) }.reason
          assert keep.call("# Repositório forno-site-demo\n")[:new]
        end
      end
    end
  end

  private
    def fetch(who = :unattended)
      acting_as(who) { Brain::Extensions.routine("git_repos", :fetch) }.fetch("repositories")
    end

    def snapshot_text(reading)
      Original.find_by!(code: reading["snapshot"]).file.download.force_encoding(Encoding::UTF_8)
    end

    # A real snapshot over SNAPSHOT_LIMIT is several megabytes of git documents; this raises the same refusal for one key.
    def with_snapshot_refused_for(key)
      original = Brain::Extensions.method(:snapshot)
      Brain::Extensions.define_singleton_method(:snapshot) do |**kwargs|
        if kwargs[:key] == key
          raise Brain::Extensions::Refused.new(:snapshot_too_long, field: "content", extension: "git_repos",
            limit: Brain::Extensions::SNAPSHOT_LIMIT)
        else
          original.call(**kwargs)
        end
      end
      yield
    ensure
      Brain::Extensions.define_singleton_method(:snapshot) { |**kwargs| original.call(**kwargs) }
    end
end
