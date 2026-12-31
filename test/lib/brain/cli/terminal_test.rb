require "test_helper"

# What the CLI prints is safe for a terminal (spec/03 §4, U13, P4-02): untrusted text loses every control sequence and
# keeps its tabs, newlines and UTF-8 text; the JSON it prints keeps every string intact, with nothing a terminal acts on.
class Brain::Cli::TerminalTest < ActiveSupport::TestCase
  Terminal = Brain::Cli::Terminal

  test "strips colour, cursor and erase sequences, keeping the text" do
    assert_equal "Alerta de forno", Terminal.clean("\e[31;1mAlerta\e[0m de forno")
    assert_equal "linha", Terminal.clean("\e[2K\e[1Glinha\e[?25l")
  end

  test "strips window titles and hyperlinks whole, ended by BEL or ST" do
    assert_equal "antes  depois", Terminal.clean("antes \e]0;você foi enganado\a depois")
    assert_equal "clique aqui", Terminal.clean("\e]8;;https://exemplo.invalid\e\\clique aqui\e]8;;\e\\")
  end

  test "strips device control and private strings, two-character escapes and a lone ESC" do
    assert_equal "ab", Terminal.clean("a\eP1;2|segredo\e\\b")
    assert_equal "ab", Terminal.clean("a\e_apc\e\\b")
    assert_equal "ab", Terminal.clean("a\e(Bb")
    assert_equal "ab", Terminal.clean("a\ecb")
    assert_equal "a\tb", Terminal.clean("a\e\tb")
    assert_equal "fim", Terminal.clean("fim\e")
  end

  test "strips C0 controls but tab and newline, carriage return and DEL included" do
    assert_equal "a\tb\nc", Terminal.clean("a\tb\nc")
    assert_equal "verdadefalso", Terminal.clean("verdade\rfalso")
    assert_equal "abc", Terminal.clean("a\x00b\x07\x08c\x7F")
  end

  test "strips C1 controls, U+0085 and the 8-bit CSI among them, and the line and paragraph separators" do
    assert_equal "ab31mc", Terminal.clean("a\u0085b\u009B31mc")
    assert_equal "ab", Terminal.clean("a\u2028b")
    assert_equal "ab", Terminal.clean("a\u2029b")
    assert_equal "ab", Terminal.clean("a\u0080\u009Fb")
  end

  test "strips the bidirectional marks, embeddings, overrides and isolates that reorder what is shown" do
    assert_equal "abc", Terminal.clean("a\u202Eb\u2066c\u2069")
    assert_equal "abcd", Terminal.clean("a\u200Eb\u200Fc\u061Cd")
    assert_equal "ab", Terminal.clean("a\u202A\u202B\u202C\u202D\u2067\u2068b")
  end

  test "keeps accents, emoji and other scripts, and drops bytes that are not UTF-8" do
    assert_equal "Pão de queijo ☕ 東京 — ok", Terminal.clean("Pão de queijo ☕ 東京 — ok")
    assert_equal "ab", Terminal.clean("a\xFFb".b)
    assert_equal "", Terminal.clean(nil)
  end

  test "removes whatever else a reader cannot see, and keeps an emoji whole" do
    assert_equal "abcd", Terminal.clean("a\u200Bb\u{E0041}c\uFE00d\uFEFF")
    [ "❤️ 👩‍🍳", "می\u200Cخواهم", "क\u094D\u200Dष" ].each { assert_equal it, Terminal.clean(it) }
  end

  test "prints JSON that parses back to the same strings, with no raw control a terminal acts on" do
    value = { "title" => "a\e[31mb\u0085c\u2028d\u009Be\u202Ef\u200Eg\u200Fh\u061Ci" }
    printed = Terminal.json(value)

    assert_equal value, JSON.parse(printed)
    assert_no_match(/[\e\u0080-\u009F\u061C\u200E\u200F\u2028\u2029\u202E]/, printed)
    assert_includes printed, "\\u0085"
    assert_includes printed, "\\u200e"
  end

  test "loses to an escape no more than its line, whether or not it ends" do
    [ "\e]0;título", "\ePq", "\eX", "\e^", "\e_" ].each do |escape|
      assert_equal "Antes\nO forno", Terminal.clean("Antes#{escape}\nO forno"), escape.dump
    end
    assert_equal "Antes\nb e depois", Terminal.clean("Antes\e]0;a\nb\a e depois")
  end
end
