require "test_helper"
require "json"
require "open3"

# Brain 2's dupes.py, scored the same: test/fixtures/files/dupes_oracle.json is Brain 2's own output at the pin
# (test/import/oracle/dupes_scores.py), on bakery titles.
class Task::SimilarityTest < ActiveSupport::TestCase
  include TaskTestHelper, QueryCounting

  ORACLE = Rails.root.join("test/fixtures/files/dupes_oracle.json")
  ORACLE_SCRIPT = Rails.root.join("test/import/oracle/dupes_scores.py")
  COMMIT_FILE = Rails.root.join("test/import/oracle/BRAIN2_COMMIT")

  setup { @oracle = JSON.parse(ORACLE.read) }

  test "drops stopwords, generic verbs, single characters and numbers, and keeps five letters" do
    assert_equal %w[ confe forno lenha ], stems("Conferir o forno a lenha")
    assert_equal %w[ entre ], stems("Fazer, verificar e alinhar o time de entrega")
    assert_equal %w[ bolet pagar ], stems("Pagar 2 boletos de 2026 x")
    assert_empty stems("a o de 1 2 x")
    assert_empty stems("")
    assert_empty stems(nil)
  end

  test "strips task codes before reading the words" do
    assert_equal %w[ confe forno ], stems("TASK-0901 Conferir o forno (ver TASK-0902)")
    assert_equal %w[ forno task ], stems("forno TASK-12")
  end

  test "folds accents, case and every whitespace" do
    assert_equal %w[ acuca confe vista ], stems("Açúcar de CONFEITEIRO à vista")
    assert_equal %w[ forno lenha ok pedra ], stems("Forno\u2028a lenha\u0085e pedra\u2029ok")
  end

  test "maps stems that say the same thing" do
    assert_equal %w[ encon moinh ], stems("Reunião, call e encontro com o moinho")
    assert_equal %w[ githu recei repos ], stems("monorepo, repo, repositório, git e github das receitas")
    assert_equal %w[ custo docum sheet ], stems("docs, documentação, planilha e sheet de custos")
  end

  test "weighs a rare stem above a common one" do
    index = Task::Similarity.new([ "Conferir o forno", "Encomendar o forno novo", "Pedir lenha" ])

    assert_in_delta Math.log(4 / 2.5) + 0.1, index.weight("forno"), 1e-12
    assert_in_delta Math.log(4 / 1.5) + 0.1, index.weight("lenha"), 1e-12
    assert_in_delta Math.log(4 / 0.5) + 0.1, index.weight("ausen"), 1e-12
  end

  test "scores the same link as the same task" do
    a = profile("Pedir lenha", link: "https://forno.example/pedido/7")

    assert_equal [ 1.0, [ "mesmo link (https://forno.example/pedido/7)" ] ], index.score(a, profile("Comprar café", link: a.link))
    assert_equal 0.0, index.score(profile("Pedir lenha", link: ""), profile("Comprar café", link: "")).first
  end

  test "adds for people in common and halves for people apart" do
    a = profile("Marcar reunião com o moinho sobre a farinha", people: [ "marina-demo" ])
    b = profile("Call com o moinho: preço da farinha")

    alone, = index.score(a, b)
    together, why = index.score(a, b.with(people: Set["marina-demo", "heitor-demo"]))
    apart, why_apart = index.score(a, b.with(people: Set["heitor-demo"]))

    assert_equal 0.55, alone
    assert_equal [ 0.6, "pessoas: marina-demo" ], [ together, why.last ]
    assert_equal [ 0.28, "pessoas diferentes" ], [ apart, why_apart.last ]
  end

  test "adds when one title cites the other's code" do
    score, why = index.score(profile("Conferir o forno (ver TASK-0003)"), profile("Encomendar o forno novo", code: "TASK-0003"))

    assert_equal 0.59, score
    assert_equal "uma cita a outra no título", why.last
  end

  # Ruby's Float#round would give 0.13 and 0.29: ties go to even, and 0.285 is just below its tie in binary.
  test "rounds half to even, as Brain 2's round()" do
    { 0.125 => 0.12, 0.375 => 0.38, 0.625 => 0.62, 0.285 => 0.28, 0.6 => 0.6, 1.7 => 1.0, 0.0 => 0.0 }.each do |raw, rounded|
      assert_equal rounded, Task::Similarity.rounded(raw), raw
    end
  end

  # A request answers a repeated read from its cache, so a look there would not see a title that another process changed meanwhile.
  test "keeps no index of titles that changed while they were read, in a request too" do
    task, title = tasks(:forno), tasks(:forno).title
    right = Task::Similarity.new(Task.pluck(:title)).weight("forno")
    changed = false
    rename = ->(to) { Task.connection.raw_connection.execute("UPDATE tasks SET title = ? WHERE id = ?", [ to, task.id ]) }
    meanwhile = ->(*, payload) { changed ||= rename.("Conferir o moinho") if payload[:sql].include?("group_concat") }

    forget_kept_answers
    Task.connection.clear_query_cache
    ActiveRecord::Base.cache { ActiveSupport::Notifications.subscribed(meanwhile, "sql.active_record") { Task::Similarity.of_all } }
    rename.(title)

    assert changed
    assert_equal right, Task.uncached { Task::Similarity.of_all }.weight("forno")
  end

  test "stems as Brain 2 does" do
    @oracle["stems"].each do |given|
      assert_equal given["stems"], stems(given["text"]), given["text"]
    end
  end

  test "weighs as Brain 2 does" do
    @oracle["weights"].each do |stem, weight|
      assert_in_delta weight, index.weight(stem), 1e-12, stem
    end
  end

  test "scores every oracle pair as Brain 2 does" do
    @oracle["pairs"].each do |pair|
      assert_equal [ pair["score"], pair["why"] ], index.score(oracle_profile(pair["a"]), oracle_profile(pair["b"])),
        "#{pair["a"]["title"]} × #{pair["b"]["title"]}"
    end
  end

  test "matches Brain 2 run live at the pin" do
    brain2_dir = ENV["BRAIN2_DIR"] || File.expand_path("~/Github/oss/brain2")
    skip "Brain 2 checkout not present in this environment" unless File.file?(File.join(brain2_dir, "brainlib/dupes.py"))
    head, = Open3.capture2("git", "-C", brain2_dir, "rev-parse", "HEAD")
    skip "Brain 2 checkout is not at the pinned commit" unless head.strip == COMMIT_FILE.read.strip

    cases = { corpus: @oracle["corpus"], stems: @oracle["stems"].pluck("text"),
      pairs: @oracle["pairs"].map { it.slice("a", "b") } }
    out, err, status = Open3.capture3("python3", "-I", "-B", ORACLE_SCRIPT.to_s, "--brain2", brain2_dir, stdin_data: cases.to_json)

    assert status.success?, err
    assert_equal @oracle, JSON.parse(out)
  end

  # The scan scores only the pairs that can reach its threshold (P2-15, P10-04): above APART, a pair shares a link, or one cites
  # the other, or the stems they share are enough.
  test "scores at most APART for a pair with no stem or link in common, neither citing the other" do
    a = profile("Conferir o forno a lenha", code: "TASK-0001", project: "PROJ-1", deliverable: "PROJ-1.1", people: %w[ marina-demo ])
    b = profile("Pagar os boletos", code: "TASK-0002", project: "PROJ-1", deliverable: "PROJ-1.1", people: %w[ marina-demo heitor-demo ])

    assert_equal Task::Similarity::APART, index.score(a, b).first
    assert_empty index.pairs([ a, b ], threshold: 0.3)
    assert_equal [ [ a, b ] ], index.pairs([ a, b ], threshold: Task::Similarity::APART)
  end

  test "pairs the profiles that share enough stems, a link or a citation, in their order" do
    forno = profile("Conferir o forno a lenha", code: "TASK-0001")
    lenha = profile("Comprar lenha do forno", code: "TASK-0002")
    boletos = profile("Pagar os boletos", code: "TASK-0003", link: "https://example.com/boletos")
    link = profile("Arquivar recibos", code: "TASK-0004", link: "https://example.com/boletos")
    cites = profile("Ligar para o contador (ver TASK-0003)", code: "TASK-0005")
    alone = profile("Trocar a vitrine", code: "TASK-0006")
    one_word = profile("Medir a lenha de eucalipto do depósito novo", code: "TASK-0007")

    assert_equal [ [ forno, lenha ], [ boletos, link ], [ boletos, cites ] ],
      index.pairs([ forno, lenha, boletos, link, cites, alone, one_word ], threshold: Task::Similarity::CANDIDATE)
  end

  test "keeps every pair the full scan keeps, from any threshold above APART" do
    profiles = @oracle["pairs"].flat_map { [ oracle_profile(it["a"]), oracle_profile(it["b"]) ] }.uniq

    [ 0.21, Task::Similarity::CANDIDATE, Task::Similarity::STRONG ].each do |threshold|
      every = profiles.combination(2).select { |a, b| index.score(a, b).first >= threshold }
      kept = index.pairs(profiles, threshold:).select { |a, b| index.score(a, b).first >= threshold }

      assert_equal every, kept, "threshold #{threshold}"
    end
  end

  # The reviewer's check of the pruning (#257), kept: random profiles over titles that stress the stems (empty, the
  # line separators, accents, other scripts, task codes), shared links, citations and nil codes, at every threshold a
  # score term could cross. A term added to the score without a key in `pairs` drops pairs here.
  test "keeps every pair the full scan keeps, on seeded random profiles at every threshold" do
    words = [ "", "forno", "lenha", "boletos", "naïve", "日本語", "Conferir", "Pagar", "TASK-0001", "ver TASK-0003", "a", "x2",
      "reunião", "repo", "docs", "\u2028", "\u2029", "\u0085", "açúcar", "farinha" ]
    links = [ nil, "", "https://example.com/a", "https://example.com/b" ]
    random = Random.new(258)

    checked = 8.times.sum do
      profiles = Array.new(24) do |position|
        profile(Array.new(random.rand(0..4)) { words.sample(random:) }.join(" "), code: ([ nil, "TASK-%04d" % position ].sample(random:)),
          link: links.sample(random:), project: [ nil, "PROJ-1", "PROJ-2" ].sample(random:), deliverable: [ nil, "PROJ-1.1" ].sample(random:),
          people: %w[ marina-demo heitor-demo sonia-demo ].sample(random.rand(0..2), random:))
      end
      full = Task::Similarity.new(profiles.map(&:title))

      [ 0, 0.2, 0.2000001, 0.21, 0.3, 0.6, 1.0 ].sum do |threshold|
        every = profiles.combination(2).select { |a, b| full.score(a, b).first >= threshold }
        kept = full.pairs(profiles, threshold:).select { |a, b| full.score(a, b).first >= threshold }

        assert_equal every, kept, "threshold #{threshold} dropped #{(every - kept).first(3).map { |a, b| [ a.title, b.title ] }}"
        profiles.each do |probe|
          alike = profiles.select { full.score(probe, it).first >= threshold }
          assert_equal alike, full.near(probe, profiles, threshold:).select { full.score(probe, it).first >= threshold }, "beside #{probe.title.inspect}, threshold #{threshold}"
        end
        threshold > Task::Similarity::APART ? every.size : 0
      end
    end

    assert_operator checked, :>, 0, "no pair reached a pruned threshold, so the comparison proved nothing"
  end

  test "is the index of every task's title, and another once one of them changes, whoever changed it" do
    index = Task::Similarity.of_all
    assert_same index, Task::Similarity.of_all

    tasks(:forno).update_columns(title: "Conferir o moinho")
    assert_not_same index, Task::Similarity.of_all
    assert_equal Task::Similarity.new(Task.pluck(:title)).weight("moinh"), Task::Similarity.of_all.weight("moinh")
  end

  test "is an index of no title when there is no task yet, and of the first one after it" do
    title = tasks(:forno).title
    Task.connection.execute("PRAGMA defer_foreign_keys = ON") # rolled back with the test
    Task.delete_all
    none = Task::Similarity.of_all
    Task.create!(title:, owner: people(:voce), list: "mine", opened_on: Current.today)

    assert_equal 0, none.score(profile("Assar"), profile("Medir")).first
    assert_equal Task::Similarity.new([ title ]).weight("forno"), Task::Similarity.of_all.weight("forno")
  end

  test "keeps apart titles that read the same end to end" do
    first, second = Task.order(:id).first(2)
    first.update_columns(title: "Forno,novo")
    second.update_columns(title: "lenha\0")
    index = Task::Similarity.of_all
    first.update_columns(title: "Forno")
    second.update_columns(title: "novo,lenha\0")

    assert_not_same index, Task::Similarity.of_all
  end

  private
    def stems(text)
      Task::Similarity.stems(text).sort
    end

    def index
      @index ||= Task::Similarity.new(@oracle["corpus"])
    end

    def profile(title, **attributes)
      Task::Similarity::Profile.new(title:, **attributes)
    end

    def oracle_profile(given)
      profile(given["title"], code: given["id"], **given.slice("link", "project", "deliverable", "people").symbolize_keys)
    end
end
