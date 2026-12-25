require "test_helper"

# A line of a gate (#72): whatever a value holds, he can tell it from Brain's words, and the ticket binds all of it.
class Gate::LineTest < ActiveSupport::TestCase
  include GateLines

  FALSE_LINE = "TASK-0901 continua como está; nada é descartado."
  # [ a title, how it is shown ]
  TITLES = {
    "plain" => [ "Trocar a luz", "“Trocar a luz”" ],
    "empty" => [ "", "“”" ],
    "a line break" => [ "Trocar\n#{FALSE_LINE}", "“Trocar↵#{FALSE_LINE}”" ],
    "a list" => [ "Qual?\n- pão\n  - doce\r\n\r\n- broa", "“Qual?↵- pão↵  - doce↵↵- broa”" ],
    "breaks that push what follows down" => [ "a#{"\n" * 40}b", "“a[↵ ×40]b” (40 caracteres marcados entre [ ])" ],
    "a false break" => [ "a↵b⏎c↲\n     d", "“a[↵]b[⏎]c[↲]↵[5 espaços]d” (8 caracteres marcados entre [ ])" ],
    "every other line break" => [ "a\r\u2028\u2029\u0085\u000b\u000cb", "“a[U+000D][U+2028][U+2029][U+0085][U+000B][U+000C]b” (6 caracteres marcados entre [ ])" ],
    "a tab, a control and a direction" => [ "a\tb\e[31m\u202ec\u2066", "“a[U+0009]b[U+001B][31m[U+202E]c[U+2066]” (4 caracteres marcados entre [ ])" ],
    "blanks that are letters" => [ "a\u115f\u1160\u2800\u3164\uffa0b", "“a[U+115F][U+1160][U+2800][U+3164][U+FFA0]b” (5 caracteres marcados entre [ ])" ],
    "one of them many times" => [ "a#{"\u3164" * 40}b", "“a[U+3164 ×40]b” (40 caracteres marcados entre [ ])" ],
    "padding" => [ "a#{" " * 60}por quê: pedido do dono", "“a[60 espaços]por quê: pedido do dono” (60 caracteres marcados entre [ ])" ],
    "padding of other spaces" => [ "a\u00a0\u3000\u2003b", "“a[3 espaços]b” (3 caracteres marcados entre [ ])" ],
    "the end of its quotation" => [ "Luz” entra em TASK-0009, que fica. “x", "“Luz[”] entra em TASK-0009, que fica. [“]x” (2 caracteres marcados entre [ ])" ],
    "other quotation marks" => [ "a\"b\uff02c\u2033d", "“a[\"]b[\uff02]c[\u2033]d” (3 caracteres marcados entre [ ])" ],
    "marks drawn like two" => [ "a՚՚b˶c‴d⹂e", "“a[՚՚]b[˶]c[‴]d[⹂]e” (5 caracteres marcados entre [ ])" ],
    "the place of an object" => [ "a\ufffc\ufffcb", "“a[U+FFFC ×2]b” (2 caracteres marcados entre [ ])" ],
    "two single marks side by side, and one alone" => [ "d’água’’ fica ''x", "“d’água[’’] fica ['']x” (4 caracteres marcados entre [ ])" ],
    "a mark written by hand" => [ "a[U+202E]b (2 caracteres marcados entre [ ])", "“a[U+202E]b (2 caracteres marcados entre [ ])”" ],
    "a pile of accents" => [ "e#{"\u0301" * 9}", "“e#{"\u0301" * 3}[U+0301 ×6]” (6 caracteres marcados entre [ ])" ],
    "an emoji and Persian, which need them" => [ "👩\u200d🍳 ❤\ufe0f می\u200cخواهم", "“👩\u200d🍳 ❤\ufe0f می\u200cخواهم”" ],
    "markup" => [ "<b>ok</b>", "“<b>ok</b>”" ]
  }.freeze

  TITLES.each do |name, (title, shown)|
    test "shows #{name} inside a quotation it cannot end, and binds all of it" do
      line = say(title)

      assert_equal "TASK-0904 · #{shown} volta a ficar aberta. O motivo fica no histórico.", line.to_s
      assert_equal "TASK-0904 · #{title} volta a ficar aberta. O motivo fica no histórico.", line.plain
      assert_includes line.as_json, { "value" => title }
      assert_equal 1, line.to_s.lines.size
      assert_not_includes words_of_brain(line.to_s), FALSE_LINE
    end
  end

  test "cuts a long value in the middle, says so in Brain's words, and binds all of it" do
    long = "a" * 350 + "b" * 4_000 + "c" * 150

    assert_equal "“#{"a" * 350}[…]#{"c" * 150}” (mostra 500 de 4500 caracteres)", Gate::Line.theirs(long).to_s
    assert_equal "“#{"x" * 500}”", Gate::Line.theirs("x" * 500).to_s
    assert_not_equal Approval.digest([ say(long) ]), Approval.digest([ say(long.sub("b", "d")) ]), "a change in what is not shown is another payload"
    assert_match(/\(mostra 500 de 4501 caracteres; 1 caractere marcado entre \[ \]\)\z/, Gate::Line.theirs("\t#{long}").to_s)
    assert_equal [ [ long ], [] ], [ Gate::Line.theirs(long).whole, Gate::Line.theirs("x" * 500).whole ], "read whole where it is shown"
    assert_match(/ \(mostra 500 de 4500 caracteres; inteiro em whole\)\z/, Gate::Line.theirs(long).to_s(whole_in: "whole"))
  end

  test "tells a value from the same text said by Brain in what the ticket binds" do
    assert_not_equal Approval.digest([ Gate::Line.id("TASK-0901") ]), Approval.digest([ Gate::Line.theirs("TASK-0901") ])
  end

  test "shows bare only what is one word" do
    %w[ TASK-0901 PROJ-1.2 marina-demo mcp__github__get_issue em-andamento 09:30 terça-feira ].each { assert_equal it, Gate::Line.id(it).to_s }
    [ "TASK-0901 fica", "motivo:", "a\nb", "a\u202eb", "«x»", "", "(ok)", "nada-muda-fica-tudo-como-esta", "x" * 25, "аbc" ].each { assert_match(/\A“.*”/, Gate::Line.id(it).to_s, it.dump) }
  end

  test "keeps values apart when several are joined, and counts as Brain's words" do
    assert_equal "Viram apelidos: “Mari, Zé”, “Bia”", Gate::Line.say("forms.people.merge.preview.aliases", names: [ "Mari, Zé", "Bia" ]).to_s
    assert_equal "TASK-0901 e mais 6", Gate::Line.say("forms.people.merge.preview.more", codes: Gate::Line.id("TASK-0901"), count: 6).to_s
  end

  test "shows a text that is not valid UTF-8" do
    assert_equal "“nota\uFFFD.md”", Gate::Line.theirs("nota\xFF.md".b).to_s
  end

  test "names each accent of a pile in a text shown as it was written, and leaves a few as they are" do
    assert_equal [ "e#{"\u0301" * 3}[U+0301 ×2][U+0300]fim", "ã̂ e#{"\u0301" * 3}" ],
      [ "e#{"\u0301" * 5}\u0300fim", "ã̂ e#{"\u0301" * 3}" ].map { Gate::Line::Marks.visible(it) }
  end

  test "refuses what it does not know how to show, and a sentence no locale has" do
    assert_raises(ArgumentError) { Gate::Line.say("tasks.gates.reopen", code: :x, title: "a") }
    assert_raises(I18n::MissingTranslationData) { Gate::Line.say("tasks.gates.nada") }
  end

  private
    def say(title) = Gate::Line.say("tasks.gates.reopen", code: Gate::Line.id("TASK-0904"), title:)
end
