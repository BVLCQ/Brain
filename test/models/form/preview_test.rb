require "test_helper"

# What a date or a duration typed in a form says it is (E-15, L-06): the server's reading, in words, with the time zone of
# the machine (B-14) and no parser of its own anywhere else. Today is Monday 14 December 2026.
class Form::PreviewTest < ActiveSupport::TestCase
  include TaskTestHelper

  test "says what a due date means: the weekday and day, and how far it is" do
    {
      "hoje" => "seg 14/12 · hoje", "amanhã" => "ter 15/12 · amanhã", "sex" => "sex 18/12 · em 4 dias", "+3d" => "qui 17/12 · em 3 dias",
      "20/12" => "dom 20/12 · em 6 dias", "20/11" => "sex 20/11 · há 24 dias, já passou", "13/12" => "dom 13/12 · ontem, já passou",
      "2026-12-14" => "seg 14/12 · hoje", "seg" => "seg 21/12 · em 7 dias"
    }.each do |text, label|
      preview = Form::Preview.read("due", text)

      assert_predicate preview, :ok?, text
      assert_equal label, preview.label, text
    end
  end

  test "names the year only when it is not this one" do
    assert_equal "ter 05/01/2027 · em 22 dias", Form::Preview.read("due", "05/01/2027").label
    assert_equal "2027-01-05", Form::Preview.read("due", "05/01/2027").value
  end

  # P4-17: what Brain understood is seen before it is saved.
  test "shows the year it took for a day and month that already passed" do
    assert_equal [ "sex 15/01/2027 · em 32 dias", "2027-01-15" ], Form::Preview.read("due", "15/01").then { [ it.label, it.value ] }
  end

  test "says what the day a thing was done means, and never that it is late" do
    {
      "hoje" => "seg 14/12 · hoje", "ontem" => "dom 13/12 · ontem", "sex" => "sex 11/12 · há 3 dias", "15/01" => "qui 15/01 · há 333 dias",
      "20/12" => "sáb 20/12/2025 · há 359 dias", "" => "em branco é hoje"
    }.each { |text, label| assert_equal label, Form::Preview.read("past", text).label, text }

    [ "amanhã", "a" * 500 ].each { assert_match(/\Adata não reconhecida: .+ontem/, Form::Preview.read("past", it).label) }
  end

  test "says what a duration means, in the words the cards use" do
    { "90m" => "1h30", "2h" => "2h", "1h30" => "1h30", "1d" => "8h", "45" => "45 min", "0" => "0 min" }.each do |text, label|
      assert_equal [ "ok", label ], Form::Preview.read("effort", text).then { [ it.status, it.label ] }, text
    end
    assert_equal 90, Form::Preview.read("effort", "1h30").value
  end

  test "says nothing was typed, not that it is wrong" do
    [ nil, "", "   ", "\u2028" ].each do |text|
      assert_equal [ "blank", "sem prazo", nil ], Form::Preview.read("due", text).then { [ it.status, it.label, it.value ] }
      assert_equal [ "blank", "sem estimativa" ], Form::Preview.read("effort", text).then { [ it.status, it.label ] }
    end
  end

  test "gives the refusal itself when the text cannot be read, never a guess" do
    due = Form::Preview.read("due", "depois de amanhã")
    assert_predicate due, :error?
    assert_equal "data não reconhecida: 'depois de amanhã' (hoje · amanhã · sex · +3d · 20/10 · 2026-10-20)", due.label
    assert_nil due.value

    assert_equal "data inexistente: '29/02' não existe no calendário de 2027", Form::Preview.read("due", "29/02").label
    assert_equal "duração inválida: '1,5h' (ex.: 90m, 2h, 1h30, 1d)", Form::Preview.read("effort", "1,5h").label
  end

  test "refuses a text no date or duration is as long as, without parsing it, and any control character" do
    [ "a" * 500, "9" * 5000 ].each { |text| assert_predicate Form::Preview.read("due", text), :error?, text.size }
    [ "\u202e", "📅", "\u200b" ].each { |text| assert_predicate Form::Preview.read("effort", text), :error?, text.inspect }
  end

  test "answers bytes that are no text with a refusal a page can carry" do
    answer = Form::Preview.read("due", "ho\x80je")

    assert_equal [ "error", "ho\uFFFDje", true ], [ answer.status, answer.text, answer.label.valid_encoding? ]
  end

  test "reads a text with U+0085, U+2028 and U+2029 around it as the text without them" do
    [ "\u0085", "\u2028", "\u2029" ].each do |space|
      assert_equal "ter 15/12 · amanhã", Form::Preview.read("due", "#{space}amanhã#{space}").label
      assert_equal "1h30", Form::Preview.read("effort", "#{space}1h30#{space}").label
    end
  end

  test "reads today in the machine's zone, so the same instant is two days in two zones" do
    travel_to Time.utc(2026, 12, 15, 1, 30) do
      assert_equal "seg 14/12 · hoje", Form::Preview.read("due", "hoje").label

      Current.zone = ActiveSupport::TimeZone["Pacific/Auckland"]
      assert_equal "ter 15/12 · hoje", Form::Preview.read("due", "hoje").label
      assert_equal "qua 16/12 · amanhã", Form::Preview.read("due", "amanhã").label
    end
  ensure
    Current.reset
  end

  test "refuses a kind it does not know" do
    assert_raises(ArgumentError) { Form::Preview.read("weight", "1") }
  end
end
