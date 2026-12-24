require "test_helper"

# The app-side git watcher (G-07, P4-09 part B; ADR-0021 item 1): a fetch's new commits on the remote's default branch
# whose subject cites a task's or a deliverable's code become `pr_merged` signals, each acted through the same commands'
# methods — `Task#close`, `Deliverable#mark("feito")` — with signal and change in one transaction, so a refusal records
# nothing and costs one record, never the fetch. A commit on another branch (pushed, unmerged) and a code the message
# only quotes close nothing. Every repository is a real git repository in a temporary folder, its remote a bare one;
# the first fetch sets the tip the next ones read from, as a watched repository lives.
class Watchers::CommitsTest < ActiveSupport::TestCase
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
    fetch
  end

  teardown do
    ENV["HOME"] = @before_home
  end

  test "reads only what a subject cites: the current form of a code, outside quotes" do
    assert_equal [ "TASK-0908", "PROJ-92.2" ], Watchers::Commits.citations("Fecha TASK-0908 com a tabela PROJ-92.2")
    assert_equal [ "PROJ-92.2" ], Watchers::Commits.citations("o PR mescla PROJ-92.2.")
    assert_equal [ "TASK-0908" ], Watchers::Commits.citations("TASK-0908\u2028pronto"), "a line separator does not break the word"
    assert_equal [ "TASK-0908" ], Watchers::Commits.citations("TASK-0908\u0000pronto"), "nor a null byte"

    assert_empty Watchers::Commits.citations(%(Reabriu "TASK-0908" sem pedir a você)), "a quoted mention is not a citation"
    assert_empty Watchers::Commits.citations("‘TASK-0908’ disse ele")
    assert_empty Watchers::Commits.citations("task-0908 pronto"), "lowercase is prose, not the code"
    assert_empty Watchers::Commits.citations("A-0908 e P92.2 fechados"), "legacy forms are accepted on input, not citations"
    assert_equal [ "PROJ-92" ], Watchers::Commits.citations("PROJ-92 no ar"), "the project cites no deliverable"
    assert_equal [ "TASK-09087" ], Watchers::Commits.citations("TASK-09087 ampliado"), "a longer number is another code"
  end

  test "closes the task a default-branch commit cites, on the commit as its signal" do
    sha = push_to(@remote, { "cardapio.md" => "Panetone no cardápio\n" }, "Cardápio de Natal impresso (TASK-0908)")
    fetch

    task = tasks(:cardapio).reload
    assert task.closed?
    assert Event.where(action: "repository_fetched").order(:id).last.particulars["default"]
    evidence = Evidence.where("json_extract(details, '$.commit') = ?", sha).sole
    assert_equal [ "forno-site-demo", "origin/main" ], evidence.details.values_at("repository", "branch")
    recorded = evidence.events.sole
    assert_equal [ "observado", Event.where(action: "repository_fetched").order(:id).last.source ],
      [ recorded.prov, recorded.source ], "the signal says where it was read: the fetch's snapshot"

    closed = task.events.find_by!(action: "task_closed")
    assert_equal [ evidence.id, "commit na branch padrão: Cardápio de Natal impresso (TASK-0908)" ],
      [ closed.particulars["evidence_id"], closed.particulars["how"] ]
    assert_equal [ "extension", "git_repos", "unattended", "observado" ], [ closed.actor_kind, closed.actor_name, closed.presence, closed.prov ]
    assert_not closed.by_owner?, "the origin is true: the watcher's act is never the owner's"
    assert Event.done_alone.include?(closed)
  end

  test "marks the deliverable the commit cites done, and invents no win" do
    push_to(@remote, { "precos.md" => "Tabela publicada\n" }, "Tabela de preços no ar (PROJ-92.2)")
    fetch

    deliverable = deliverables(:precos).reload
    assert deliverable.done?
    marked = deliverable.events.find_by!(action: "deliverable_marked")
    assert marked.particulars["evidence_id"].present?
    assert marked.particulars["how"].present?
    assert_empty deliverable.wins, "the watcher invents no win; the agent's rich mark does"
  end

  test "acts once per cited record, and a second fetch of the same tip adds nothing" do
    push_to(@remote, { "cardapio.md" => "Panetone\n" }, "Cardápio impresso (TASK-0908), tabela no ar (PROJ-92.2)")
    assert_difference -> { Evidence.count }, 2 do
      fetch
    end

    assert tasks(:cardapio).reload.closed?
    assert deliverables(:precos).reload.done?
    assert_equal [ "repository_fetched", "evidence_recorded", "task_closed", "evidence_recorded", "deliverable_marked" ],
      Event.order(:id).last(5).map(&:action)

    assert_no_difference -> { Evidence.count } do
      assert_equal "sem_novidade", fetch.sole["outcome"]
    end
    assert_equal 1, tasks(:cardapio).events.where(action: "task_closed").count
    assert_equal 1, deliverables(:precos).events.where(action: "deliverable_marked").count
  end

  test "acts on nothing when the fetch read was not the default branch" do
    # The remote names no default, so the read fell back to the branch the work tree follows (P4-07's Branch reads it):
    # pushed work, unmerged, lists in the event and is no signal — the watcher acts on the default's commits alone.
    acting_as(:owner) do
      Brain::Extensions.acting_as("git_repos") do
        Brain::Extensions.run("git_repos.fetch") do
          snapshot = Brain::Extensions.snapshot(key: "forno-site-demo", prefix: "github", content: "leitura")[:code]
          Brain::Extensions::Repositories.fetched(@repository.id, commit: "a" * 40, branch: "origin/vitrine-demo", snapshot:, full: false,
            commits: [ { sha: "b" * 40, subject: "Cardápio impresso (TASK-0908)", author: "heitor-demo", at: Time.current.iso8601 } ],
            more: false, default: false)
        end
      end
    end

    event = Event.where(action: "repository_fetched").order(:id).last
    assert_equal [ "b" * 40, false ], event.particulars.values_at("commits", "default").then { [ it[0].sole["sha"], it[1] ] }
    assert tasks(:cardapio).reload.open?
  end

  test "closes a task a hostile subject cites, and keeps its words as data" do
    push_to(@remote, { "cardapio.md" => "Panetone\n" }, "<script>alert(1)</script> TASK-0908 pronto")
    fetch

    closed = tasks(:cardapio).reload.events.find_by!(action: "task_closed")
    assert closed.particulars["how"].include?("<script>alert(1)</script>"), "the subject is kept as it came; the faces render it escaped"
    assert_nothing_raised { Watchers::Commits.citations("TASK-0908\u0085pronto") }
  end

  test "takes nothing to a watched task, or to one the owner's word keeps open" do
    push_to(@remote, { "obra.md" => "Vidro medido\n" }, "Vidro da vitrine medido (TASK-0904)")
    assert_no_difference -> { Evidence.count } do
      fetch
    end
    assert tasks(:das).reload.open?, "a watched task never closes alone (G-10)"

    # His last word on it is that it stays open, whatever the signal (D-11) — even when he asked for the fetch himself.
    acting_as(:owner) { tasks(:cardapio).close }
    acting_as(:owner) { tasks(:cardapio).reopen(reason: "faltou o panetone") }
    push_to(@remote, { "cardapio.md" => "Panetone\n" }, "Cardápio impresso de novo (TASK-0908)")
    assert_no_difference -> { Evidence.count } do
      fetch(:owner)
    end
    assert tasks(:cardapio).reload.open?
  end

  test "adds nothing for a deliverable already done, or a code Brain does not hold" do
    acting_as(:agent) { deliverables(:precos).mark("feito", prov: "observado", source: "SRC-0001") }
    push_to(@remote, { "precos.md" => "Tabela publicada\n" }, "Tabela de preços no ar (PROJ-92.2)")

    assert_no_difference -> { Evidence.count } do
      assert_no_difference -> { deliverables(:precos).events.count } do
        fetch
      end
    end
    assert deliverables(:precos).reload.done?, "a done mark that changes nothing records no signal, the watcher's included"

    push_to(@remote, { "outra.md" => "x\n" }, "A TASK-9999 saiu do forno")
    assert_no_difference -> { Evidence.count } do
      fetch
    end
    assert tasks(:cardapio).reload.open?
  end

  test "closes nothing on a whole read, which lists no new commits" do
    # A last commit seen that is gone (a force-push, or a repository followed again) reads the whole repository: nothing
    # in it is new since a commit Brain saw, so the watcher has no new commit to act on.
    @repository.update_columns(last_commit_seen: "f" * 40)
    push_to(@remote, { "cardapio.md" => "Panetone\n" }, "Cardápio impresso (TASK-0908)")

    reading = fetch.sole
    assert_equal true, reading["full"]
    assert_empty Event.where(action: "repository_fetched").order(:id).last.particulars["commits"]
    assert tasks(:cardapio).reload.open?
  end

  # The watch runs inside the fetch's write: a crash rolls the cursor back with it, so the tip is listed — and closed —
  # by the next fetch, once. (The snapshot the read took before the write stands, as any read's does.)
  test "rolls a crashing fetch back, and the next fetch closes what the tip cites, once" do
    push_to(@remote, { "cardapio.md" => "Panetone\n" }, "Cardápio impresso (TASK-0908)")
    baseline = Event.where(action: "repository_fetched").count
    signals = Evidence.count
    with_watch_crashing do
      assert_raises(RuntimeError) { fetch }
    end

    assert_equal baseline, Event.where(action: "repository_fetched").count, "the fetch's event rolled back with it"
    assert_equal signals, Evidence.count, "no signal for a fetch that did not stand"
    assert_equal baseline_tip, @repository.reload.last_commit_seen, "the cursor stands where the last good fetch left it"
    assert tasks(:cardapio).reload.open?

    fetch
    assert tasks(:cardapio).reload.closed?
    assert_equal 1, tasks(:cardapio).events.where(action: "task_closed").count, "closed once, whatever the crashed attempt"
  end

  test "closes nothing for a revert, which arrives to take back, not to cite" do
    push_to(@remote, { "cardapio.md" => "Revertido\n" }, %(Revert "Cardápio impresso (TASK-0908)"))
    assert_no_difference -> { Evidence.count } do
      fetch
    end
    assert tasks(:cardapio).reload.open?

    # A revert of a commit the watcher already acted on adds nothing either: the close stands, the revert is quiet.
    push_to(@remote, { "cardapio.md" => "Impresso de novo\n" }, "Cardápio impresso de novo (TASK-0908)")
    fetch
    push_to(@remote, { "cardapio.md" => "Revertido de novo\n" }, %(Reverte "Cardápio impresso de novo (TASK-0908)"))
    assert_no_difference -> { Evidence.count } do
      assert_no_difference -> { Event.where(action: "task_reopened").count } do
        fetch
      end
    end
    assert tasks(:cardapio).reload.closed?, "a revert neither closes nor reopens; the owner's Desfazer does"
  end

  test "closes once when a revert arrives with its commit in one fetch" do
    push_to(@remote, { "cardapio.md" => "Impresso\n" }, "Cardápio impresso (TASK-0908)")
    push_to(@remote, { "cardapio.md" => "Impresso, revertido\n" }, %(Revert "Cardápio impresso (TASK-0908)"))
    assert_difference -> { Evidence.count }, 1 do
      fetch
    end
    assert tasks(:cardapio).reload.closed?
    assert_equal 1, tasks(:cardapio).events.where(action: "task_closed").count
  end

  test "closes for a subject that merely holds the revert word in a quoted title" do
    push_to(@remote, { "cardapio.md" => "Panetone\n" }, %(Reverter o panetone do cardápio (TASK-0908)))
    fetch
    assert tasks(:cardapio).reload.closed?
    assert Evidence.where("json_extract(details, '$.commit') is not null").exists?
  end

  test "closes a read in chunks: each chunk its own event and cursor, each record once" do
    with_chunk_size(1) do
      push_to(@remote, { "cardapio.md" => "Impresso\n" }, "Cardápio impresso (TASK-0908)")
      push_to(@remote, { "centeio.md" => "Provado\n" }, "Centeio provado (TASK-0905)")
      push_to(@remote, { "forno.md" => "Aceso\n" }, "Forno aceso (TASK-0901)")
      fetch

      events = Event.where(action: "repository_fetched").order(:id).last(3)
      assert_equal %w[TASK-0908 TASK-0905 TASK-0901],
        events.map { it.particulars["commits"].sole["subject"][/\((TASK-\d+)\)/, 1] }, "one commit a chunk, oldest first"
      assert_equal events.last.particulars["to"], @repository.reload.last_commit_seen
      assert tasks(:cardapio).reload.closed?
      assert tasks(:centeio).reload.closed?
      assert tasks(:forno).reload.closed?
    end
  end

  test "a crash in the second chunk loses nothing closed, and the next fetch closes the rest, once" do
    with_chunk_size(1) do
      push_to(@remote, { "cardapio.md" => "Impresso\n" }, "Cardápio impresso (TASK-0908)")
      push_to(@remote, { "centeio.md" => "Provado\n" }, "Centeio provado (TASK-0905)")
      push_to(@remote, { "forno.md" => "Aceso\n" }, "Forno aceso (TASK-0901)")
      with_watch_raising_on(2) do
        assert_raises(RuntimeError) { fetch }
      end

      # The first chunk stands: its close and its cursor. The rest is nobody's yet.
      assert tasks(:cardapio).reload.closed?
      assert tasks(:centeio).reload.open?
      assert tasks(:forno).reload.open?
      assert_equal Event.where(action: "repository_fetched").order(:id).last.particulars["to"], @repository.reload.last_commit_seen

      fetch
      assert tasks(:centeio).reload.closed?
      assert tasks(:forno).reload.closed?
      assert_equal 1, tasks(:cardapio).events.where(action: "task_closed").count, "what a chunk closed is never closed again"
    end
  end

  test "a refusal in one chunk does not stop the others" do
    with_chunk_size(1) do
      push_to(@remote, { "obra.md" => "Vidro medido\n" }, "Vidro da vitrine medido (TASK-0904)")
      push_to(@remote, { "cardapio.md" => "Impresso\n" }, "Cardápio impresso (TASK-0908)")
      fetch

      assert tasks(:das).reload.open?, "a watched task is refused in its chunk, and its chunk alone"
      assert tasks(:cardapio).reload.closed?
    end
  end

  test "holds the write lock for about a second at most, at 200 commits" do
    # The read's commits, newest first, as Reading lists them: the tip first, the oldest last.
    listed = 200.times.map do |i|
      sha = format("%040x", 299 - i)
      { "sha" => sha, "subject" => "Fornada #{200 - i}", "author" => "heitor-demo", "at" => Time.current.iso8601 }
    end
    holds = with_watch_burning(0.027) do # a close at the measured 27 ms
      acting_as(:owner) do
        @repository.record_fetch(commit: listed.first["sha"], branch: "origin/main", snapshot: "snap-demo", full: false,
          commits: listed, more: false, default: true)
      end
    end

    assert_equal 9, holds.size, "200 commits at 24 a chunk"
    # The nominal hold is 24 closes at 27 ms, ~0.65 s; the run's own jitter (parallel workers on this machine) adds
    # up to a couple of hundred milliseconds. What the bound rules out is the old single write: 200 closes, ~5.4 s.
    assert holds.all? { _1 <= 2.0 }, "no chunk held the lock past a second and a half: #{holds.map { _1.round(2) }.inspect}"
    assert_equal listed.first["sha"], @repository.reload.last_commit_seen, "the cursor stands at the tip"
  end

  test "closes nothing for a revert in the curly single quotes either" do
    push_to(@remote, { "cardapio.md" => "Revertido\n" }, %(Reverte ‘Cardápio impresso (TASK-0908)’))
    assert_no_difference -> { Evidence.count } do
      fetch
    end
    assert tasks(:cardapio).reload.open?
  end

  private
    def fetch(who = :unattended)
      acting_as(who) { Brain::Extensions.routine("git_repos", :fetch) }.fetch("repositories")
    end

    # Walks the chunking with one commit a chunk, whatever WATCH_CHUNK says.
    def with_chunk_size(size)
      original = Repository.instance_method(:watch_chunk_size)
      Repository.define_method(:watch_chunk_size) { size }
      yield
    ensure
      Repository.define_method(:watch_chunk_size, original)
    end

    # The watch raises on its `n`th call, and stands down whatever happens in the block.
    def with_watch_raising_on(n)
      original = Watchers::Commits.method(:watch)
      calls = 0
      Watchers::Commits.define_singleton_method(:watch) do |event|
        raise "a crash-demo" if (calls += 1) == n

        original.call(event)
      end
      yield
    ensure
      Watchers::Commits.define_singleton_method(:watch, original)
    end

    # The watch burns `seconds` per commit (a close at the measured 27 ms) and answers how long each call took:
    # sleep's granularity lies about a hold this small, so the burn is a busy wait, clocked per commit.
    def with_watch_burning(seconds)
      original = Watchers::Commits.method(:watch)
      holds = []
      Watchers::Commits.define_singleton_method(:watch) do |event|
        call_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        event.particulars["commits"].size.times do
          commit_started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          Process.clock_gettime(Process::CLOCK_MONOTONIC) while Process.clock_gettime(Process::CLOCK_MONOTONIC) - commit_started < seconds
        end
        holds << Process.clock_gettime(Process::CLOCK_MONOTONIC) - call_started
      end
      yield
      holds
    ensure
      Watchers::Commits.define_singleton_method(:watch, original)
    end

    # The tip the setup's own fetch left the cursor at.
    def baseline_tip
      Event.where(action: "repository_fetched").order(:id).last.particulars["to"]
    end

    def with_watch_crashing
      original = Watchers::Commits.method(:watch)
      Watchers::Commits.define_singleton_method(:watch) { |*| raise "a crash-demo" }
      yield
    ensure
      Watchers::Commits.define_singleton_method(:watch, original)
    end
end
