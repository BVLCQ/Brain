require "test_helper"

# The jump menu's ranking (E-04, the owner's pick B of `jump`): an exact code first, in any accepted form, legacy ones
# included (C-04); then titles, records before screens; then text. Fixtures skip callbacks, so the setup indexes them
# as a save would.
class JumpMenuTest < ActiveSupport::TestCase
  setup do
    [ Person, Task, Decision, Win, Original, Artifact ].each { it.find_each(&:reindex) }
  end

  test "lists every screen of the nav registry, in its order, when nothing is typed" do
    [ nil, "", "   ", "\u2028" ].each do |query|
      results = JumpMenu.new(query).results

      assert_equal [ *Nav.entries.map(&:path), "/perguntas/nova" ], results.map(&:path), query.inspect
      assert results[...-1].all? { it.kind == :page && it.reason.nil? }
      assert_equal [ :ask, "Perguntar ao Brain…" ], [ results.last.kind, results.last.title ]
    end
  end

  test "opens a record by its exact code, in the current form or a legacy one" do
    { "TASK-0901" => "/tarefas/TASK-0901", "a-901" => "/tarefas/TASK-0901", "D-0901" => "/decisoes/DEC-0901",
      "G91" => "/planejamento/GOAL-91", "P91" => "/planejamento/PROJ-91", "PROJ-91.1" => "/planejamento/PROJ-91.1",
      "ASK-0901" => "/revisao/ASK-0901", "R-0901" => "/revisao/PROP-0901", "SRC-0901" => "/documentos/SRC-0901" }.each do |query, path|
      first = JumpMenu.new(query).results.first

      assert_equal path, first.path, query
      assert_equal :exact_code, first.reason, query
    end
  end

  test "names the record found by its code with its kind, its code and its title" do
    task = JumpMenu.new("TASK-0901").results.first
    assert_equal [ :task, "TASK-0901", "Conferir o forno a lenha" ], [ task.kind, task.code, task.title ]

    goal = JumpMenu.new("GOAL-91").results.first
    assert_equal [ :goal, "GOAL-91", goals(:sem_sustos).title ], [ goal.kind, goal.code, goal.title ]

    question = JumpMenu.new("ASK-0901").results.first
    assert_equal [ :question, "ASK-0901", questions(:empreiteiro).text ], [ question.kind, question.code, question.title ]
  end

  test "lists a document once, under its original's code" do
    results = JumpMenu.new("SRC-0901").results

    assert_equal 1, results.count { it.path == "/documentos/SRC-0901" }
    assert_equal :document, results.first.kind
  end

  test "ranks records with the words in their title above screens, and text-only matches last" do
    results = JumpMenu.new("forno").results.reject { it.kind == :ask }
    reasons = results.map(&:reason)

    assert_includes results.map(&:code), "TASK-0901"
    assert_equal reasons.sort_by { [ :exact_code, :title, :text ].index(it) }, reasons, "exact code, then title, then text"
    assert results.select { it.reason == :title }.all? { Folding.fold(it.title).include?("forno") }
  end

  test "finds a screen by its name, whatever the accents" do
    %w[ revisao Revisão REVISAO ].each do |query|
      page = JumpMenu.new(query).results.find { it.kind == :page }

      assert_equal [ "/revisao", "Revisão", :title ], [ page.path, page.title, page.reason ], query
    end
  end

  test "finds a person by name and opens their page by slug" do
    person = JumpMenu.new("sonia").results.find { it.kind == :person }

    assert_equal [ "/pessoas/sonia-demo", nil, "Sônia-demo" ], [ person.path, person.code, person.title ]
  end

  test "finds a merged person as the person who absorbed them, never as the merged row" do
    acting_as(:owner) { people(:sonia_demo).merge(into: people(:caio_demo)) }

    found = JumpMenu.new("sonia").results.select { it.kind == :person }
    assert_equal [ "/pessoas/caio-demo" ], found.map(&:path)
  end

  test "finds nothing for a code no record has, or words no record holds" do
    [ "TASK-9999", "xyzzy plugh", "--", "<script>" ].each do |query|
      assert_equal [ :ask ], JumpMenu.new(query).results.map(&:kind), query
    end
  end

  test "offers Perguntar ao Brain after the records and screens, with what was typed as the question, never in the address" do
    ask = JumpMenu.new("  quando o forno\u2028foi conferido?  ").results.last

    assert_equal [ :ask, "Perguntar ao Brain: “quando o forno foi conferido?”", "/perguntas/nova", nil ], [ ask.kind, ask.title, ask.path, ask.code ]
    assert_equal "Perguntar ao Brain: “#{"a" * 79}…”", JumpMenu.new("a" * 200).results.last.title
  end

  test "keeps to the limit" do
    assert_operator JumpMenu.new("o").results.size, :<=, JumpMenu::LIMIT
  end
end

# An extension's records in the jump menu (O-05, Q-17 A), with the test-only `batches` extension: found by code and by
# title while it is on, at its page's address; gone while it is off, when only an exact code still answers, with a
# result that opens the page saying the area is off.
class JumpMenuWithExtensionTest < ActiveSupport::TestCase
  include TestExtension

  test "finds its records by exact code and by title while it is on" do
    turn_on_test_extension

    by_code = JumpMenu.new("batch-2").results.first
    assert_equal [ :record, "BATCH-0002", "Broa de milho", "/fornadas/BATCH-0002", :exact_code ],
      [ by_code.kind, by_code.code, by_code.title, by_code.path, by_code.reason ]

    by_title = JumpMenu.new("broa").results.find { it.code == "BATCH-0002" }
    assert_equal [ :record, "/fornadas/BATCH-0002", :title ], [ by_title.kind, by_title.path, by_title.reason ]
  end

  test "leaves its records out while it is off, and answers an exact code with its area off" do
    turn_on_test_extension
    turn_off_test_extension

    assert_nil JumpMenu.new("broa").results.find { it.code == "BATCH-0002" }
    assert_nil JumpMenu.new("pão de queijo").results.find { it.code == "BATCH-0001" }

    off = JumpMenu.new("BATCH-0002").results.first
    assert_equal [ :area_off, "BATCH-0002", "Fornadas", "/fornadas/BATCH-0002", :area_off ], [ off.kind, off.code, off.title, off.path, off.reason ]
  end

  test "finds a record by title with its accents folded, as the Core's are" do
    turn_on_test_extension

    assert_equal "Pão de queijo", JumpMenu.new("pao").results.find { it.code == "BATCH-0001" }&.title
    assert_equal "Pão de queijo", JumpMenu.new("QUEIJO").results.find { it.code == "BATCH-0001" }&.title
  end

  test "caps each record type's title matches, ranked after the pages whose title has what was typed" do
    turn_on_test_extension
    Batches::Batch.insert_all((10..39).map { { code: "BATCH-00#{it}", title: "Fornada #{it} de broa" } }, record_timestamps: true)

    results = JumpMenu.new("fornada").results
    batches = results.select { it.code&.start_with?("BATCH-") }
    assert_equal JumpMenu::EXTENSION_RECORDS, batches.size
    assert_equal %w[ BATCH-0010 BATCH-0011 BATCH-0012 ], batches.first(3).map(&:code), "in code order"
    page = results.index { it.kind == :page && it.path == "/fornadas" }
    assert page, "the page stays in the list"
    assert_operator page, :<, results.index(batches.first)
  end

  test "reads an off extension's records from its table by name, never through its own class (spec/11 §3)" do
    turn_on_test_extension
    turn_off_test_extension
    page = ExtensionPage.find("/fornadas/BATCH-0002")
    batch = Batches.send(:remove_const, :Batch)

    assert page.holds?("BATCH-0002")
    assert_not page.holds?("BATCH-0404")
    assert_equal 2, page.stored
    assert_equal [ :area_off, "BATCH-0002" ], JumpMenu.new("BATCH-0002").results.first&.then { [ it.kind, it.code ] }
  ensure
    Batches.const_set(:Batch, batch) if batch
  end

  test "answers nothing for a code of its prefix that no record has" do
    assert_empty JumpMenu.new("BATCH-0404").results.select { it.code }
  end
end
