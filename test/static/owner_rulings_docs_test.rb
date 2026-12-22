require "test_helper"

# docs/plan/QUESTIONS.md: when the owner answers, the PR that records the answer fixes the docs it touches. The
# wireframe's answers (decisions.md § O, 2026-12-14) change a label, move the areas editor and add work, so the
# spec, the plan and the ADRs must say what the rulings say, and every ruling must be built by a plan task (N-13).
class OwnerRulingsDocsTest < ActiveSupport::TestCase
  DOCS = Rails.root.join("docs")
  PHASES_DIR = DOCS.join("plan/phases")
  # A task's id, its part's letter included (`P4-11b`, `P3-11a`), as PlanOrderTest reads it.
  TASK_ID = /\AP\d+-\d+[a-z]?\z/

  def setup
    @tasks = {}
    PHASES_DIR.glob("phase-*.md").each do |path|
      path.read.each_line do |line|
        cells = line.split(/(?<!\\)\|/).map(&:strip)
        next unless cells[1]&.match?(TASK_ID) && cells.size >= 7

        @tasks[cells[1]] = { title: cells[2], do: cells[3], done_when: cells[4], rulings: cells[5] }
      end
    end
  end

  def ruling_ids(letter)
    DOCS.join("product/decisions.md").read.scan(/^\| (#{letter}-\d+) \|/).flatten
  end

  def spec_area_row(name)
    DOCS.join("spec/04-ui.md").read.lines.find { |line| line.start_with?("| #{name}") }
  end

  test "the reveal action is \"Mostrar na pasta\" on every system (O-08)" do
    %w[spec/04-ui.md plan/phases/phase-2-app-read.md adr/0006-originals-in-active-storage.md].each do |doc|
      text = DOCS.join(doc).read

      assert_no_match(/Mostrar no Finder|Abrir pasta/, text, "#{doc} still names the label the owner rejected (O-08)")
      assert_includes text, "Mostrar na pasta", doc
    end
    assert_includes @tasks.fetch("P2-09")[:do], "Mostrar na pasta"
  end

  test "areas have one editor, Configurações › Perfil › Áreas (O-01)" do
    %w[P3-11a P3-11b].each do |part|
      assert_no_match(/\bareas\b/i, @tasks.fetch(part)[:do], "#{part} still edits areas in the Portfólio")
    end
    assert_includes @tasks.fetch("P3-13")[:do], "Perfil › Áreas"
    assert_includes @tasks.fetch("P3-13")[:rulings], "O-01"
    assert_includes @tasks.fetch("P2-13")[:do], "Configurações › Perfil › Áreas"

    assert_includes spec_area_row("Portfólio"), "linking to Configurações › Perfil › Áreas"
    assert_match(/Perfil \(C-10; with Áreas, the one editor/, spec_area_row("Configurações"))
  end

  test "every page's number key is editable, with a default (O-09)" do
    assert_no_match(/stable number keys/, @tasks.fetch("P2-12")[:do])
    assert_includes @tasks.fetch("P2-12")[:rulings], "O-09"
    assert_includes @tasks.fetch("P3-13")[:do], "Atalhos"
    assert_includes spec_area_row("Configurações"), "Atalhos"
  end

  test "/ask is a conversation, built by a plan task (O-02)" do
    ask = @tasks.values.find { |task| task[:rulings].include?("O-02") }

    assert ask, "no plan task builds /ask as a conversation (O-02)"
    assert_includes ask[:do], "Perguntar ao Brain"
    assert_includes ask[:do], "MCP"
  end

  test "every ruling the wireframe raised is built by a plan task (N-13)" do
    rulings = ruling_ids("O")
    assert_equal (1..9).map { |n| format("O-%02d", n) }, rulings

    cited = @tasks.values.flat_map { |task| task[:rulings].scan(/O-\d+/) }.uniq
    assert_empty rulings - cited, "rulings with no plan task: #{(rulings - cited).join(', ')}"
  end
end
