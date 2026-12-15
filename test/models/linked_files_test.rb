require "test_helper"

# The files of a plan node (L-05; Brain 2's linked.collect, fixed in 2.62.0): one row per document, the original and
# its summary together; a deliverable sees only its own, a project all of its own.
class LinkedFilesTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "gives a deliverable only the documents linked to it" do
    assert_equal %w[ SRC-0902 ], LinkedFiles.new("PROJ-91.1").files.map(&:id)
    assert_empty LinkedFiles.new("P91.3").files
  end

  test "gives a project all of its documents, and a goal those of its projects" do
    assert_equal %w[ SRC-0901 SRC-0902 ], LinkedFiles.new("PROJ-91").files.map(&:id)
    assert_equal %w[ SRC-0901 SRC-0902 SRC-0903 ], LinkedFiles.new("GOAL-91").files.map(&:id)
  end

  test "shows one row per document, with the summary and the original as its two tabs" do
    file = LinkedFiles.new("PROJ-91.1").files.sole

    assert_equal [ "Planta da reforma", "artefato", Date.new(2026, 12, 8), "planta-da-reforma.md", "md", "PROJ-91.1", %w[ PROJ-91 ], %w[ resumo original ] ],
      file.to_h.values_at(:name, :kind, :date, :filename, :ext, :deliverable, :projects, :tabs)
  end

  test "adds the originals a record cites, once each" do
    files = LinkedFiles.new("PROJ-91.1", sources: [ "SRC-0905", "src-902", "chat", nil ]).files

    assert_equal %w[ SRC-0902 SRC-0905 ], files.map(&:id)
    assert_equal [ "documento", %w[ original ] ], files.last.to_h.values_at(:kind, :tabs)
  end

  test "finds nothing for a code that is no plan node" do
    assert_empty LinkedFiles.new("TASK-0901").files
  end
end
