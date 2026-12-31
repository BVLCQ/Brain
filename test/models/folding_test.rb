require "test_helper"

class FoldingTest < ActiveSupport::TestCase
  test "lowercases and drops accents" do
    assert_equal "sonia-demo", Folding.fold("Sônia-Demo")
    assert_equal "voce (demo)", Folding.fold("VOCÊ (demo)")
  end

  test "decomposes compatibility forms" do
    assert_equal "fi", Folding.fold("\uFB01")
  end

  test "collapses and trims every kind of whitespace" do
    assert_equal "marina demo", Folding.fold("  marina\u2028\u2029\u0085\u00A0\tdemo \n")
  end

  test "folds nothing to an empty string" do
    assert_equal "", Folding.fold(nil)
    assert_equal "", Folding.fold(" \u2028 ")
  end

  test "folds bytes that are no text" do
    assert_equal "pao \uFFFD", Folding.fold("Pão \x80")
    assert_equal "pao \uFFFD", Folding.words("Pão \x80")
  end
end
