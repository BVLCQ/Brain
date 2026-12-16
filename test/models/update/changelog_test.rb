require "test_helper"

# The CHANGELOG.md convention (B-15): a `## <version>` section per release, one sentence, then the list.
class Update::ChangelogTest < ActiveSupport::TestCase
  test "reads the sentence and the changes of each section, newest first as written" do
    entries = Update::Changelog.parse(<<~MD)
      # Novidades do Brain

      Introdução que não é de nenhuma versão.

      ## 3.0.1 - 2026-12-20

      O Brain volta sozinho
      se uma atualização falhar.

      - Atualização: volta automática.
      * Saúde: uma checagem nova.

      ## v3.0.0

      Primeira versão.
    MD

    assert_equal %w[ 3.0.1 3.0.0 ], entries.map(&:version)
    assert_equal [ "2026-12-20", "O Brain volta sozinho se uma atualização falhar.", [ "Atualização: volta automática.", "Saúde: uma checagem nova." ] ],
      [ entries.first.date, entries.first.sentence, entries.first.changes ]
    assert_equal [ nil, "Primeira versão.", [] ], [ entries.last.date, entries.last.sentence, entries.last.changes ]
  end

  test "has no sentence for a section that opens straight into its list, and keeps the list" do
    entry = Update::Changelog.parse("## 3.0.2\n\n- só uma mudança\n- outra\n").sole

    assert_equal [ "", [ "só uma mudança", "outra" ] ], [ entry.sentence, entry.changes ]
  end

  test "treats a release's text as untrusted: control characters go, a long sentence is cut, other headings are not versions" do
    long = "a" * 400
    entries = Update::Changelog.parse("## 3.0.3\n\nTexto\e[31m com escape\u0000 e\u0085 U+0085.\u2028\n\n## 4.0.0\n\n#{long}\n\n## 3.0.4\n\n#{long}\n")

    assert_equal %w[ 3.0.3 3.0.4 ], entries.map(&:version)
    assert_equal "Texto[31m com escape e U+0085.", entries.first.sentence
    assert_operator entries.last.sentence.length, :<=, Update::Changelog::SENTENCE_LIMIT
  end

  test "reads the bytes of a download as UTF-8, whatever encoding they arrive tagged with" do
    entry = Update::Changelog.parse("## 3.0.1\n\nAtualização sem pão velho.\n\n- Início: não trava\xFF.\n".b).sole

    assert_equal [ "Atualização sem pão velho.", [ "Início: não trava." ] ], [ entry.sentence, entry.changes ]
  end

  test "reads nothing from a file that is not there, and the project's own CHANGELOG.md" do
    assert_empty Update::Changelog.read(Rails.root.join("tmp/nope.md"))
    assert_includes Update::Changelog.read(Rails.root.join("CHANGELOG.md")).map(&:version), Brain::Constants::VERSION
    assert Update::Changelog.read(Rails.root.join("CHANGELOG.md")).all? { it.sentence.present? }, "every release opens with its sentence"
  end
end
