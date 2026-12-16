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

      assert_equal Nav.entries.map(&:path), results.map(&:path), query.inspect
      assert results.all? { it.kind == :page && it.reason.nil? }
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
    results = JumpMenu.new("forno").results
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

  test "finds nothing for a code no record has, or words no record holds" do
    [ "TASK-9999", "xyzzy plugh", "--", "<script>" ].each do |query|
      assert_empty JumpMenu.new(query).results, query
    end
  end

  test "keeps to the limit" do
    assert_operator JumpMenu.new("o").results.size, :<=, JumpMenu::LIMIT
  end
end
