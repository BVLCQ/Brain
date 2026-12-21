require "test_helper"
require_relative "import_test_helper"

# The oracle helper that reads Brain 2's str() renderings of a history value as Brain's own (read-tools-project):
# the booleans, None and a bracketed list of single-quoted strings. A word inside a quoted string and the prose of a
# note are never rewritten, so a wrong note still fails the comparison.
class ImportTestHelperPythonStrTest < ActiveSupport::TestCase
  test "reads Brain 2's str() renderings as Brain renders them" do
    assert_equal "due_confirmed=true, blocked_by=[\"TASK-0003\"], status=fazendo",
      ImportTestHelper.python_str("due_confirmed=True, blocked_by=['TASK-0003'], status=fazendo")
    assert_equal "parked=true", ImportTestHelper.python_str("parked=True")
    assert_equal "encerrada=false", ImportTestHelper.python_str("encerrada=False")
    assert_equal "esforco=", ImportTestHelper.python_str("esforco=None"), "a None reads as the blank Ruby's to_s gives"
    assert_equal "pessoas=[\"marina-demo\", \"caio-demo\"]", ImportTestHelper.python_str("pessoas=['marina-demo', 'caio-demo']")
    assert_equal "agenda=[\"\", \"cheia\"]", ImportTestHelper.python_str("agenda=['', 'cheia']"), "every item's quote style reads as Ruby's"
  end

  test "leaves the prose, a quoted word and plain values alone" do
    assert_equal "obra em andamento", ImportTestHelper.python_str("obra em andamento")
    assert_equal "prioridade=alta, prazo=2026-01-01", ImportTestHelper.python_str("prioridade=alta, prazo=2026-01-01")
    assert_equal "O cliente escreveu 'True' na folha", ImportTestHelper.python_str("O cliente escreveu 'True' na folha")
    assert_equal "anotado em [\"True\"] e em true", ImportTestHelper.python_str("anotado em ['True'] e em True"),
      "a quoted word keeps its case, only the quote style reads as Ruby's; a bare token reads as Brain's boolean"
  end
end
