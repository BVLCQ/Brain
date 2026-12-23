require "test_helper"

# What a combobox offers (ui-style.md §6): people by any name they answer to, the rest by the words of their code and
# title, folded as names are, never more than eight.
class Form::OptionsTest < ActiveSupport::TestCase
  test "finds a person by their name, slug or alias, without accents or case" do
    acting_as(:owner) { people(:marina_demo).aliases.create!(name: "Mari Confeiteira") }

    assert_equal %w[ marina-demo ], Form::Options.search("people", "MARINA").map(&:value)
    assert_equal %w[ marina-demo ], Form::Options.search("people", "confeiteira").map(&:value)
    assert_equal %w[ sonia-demo ], Form::Options.search("people", "Sônia").map(&:value)
    assert_equal %w[ sonia-demo ], Form::Options.search("people", "sonia").map(&:value)
  end

  test "lists the first people by name when nothing is typed, and never a merged one" do
    assert_operator Form::Options.search("people", "").size, :>=, 5
    assert_equal Form::Options.search("people", "").map(&:label).sort, Form::Options.search("people", nil).map(&:label).sort
    assert_equal [], Form::Options.search("people", "zzzz")
  end

  test "finds projects and deliverables by the words of their code and title" do
    assert_equal %w[ PROJ-91 ], Form::Options.search("projects", "reforma").map(&:value)
    assert_equal %w[ PROJ-91 ], Form::Options.search("projects", "proj-91").map(&:value)
    assert_equal %w[ PROJ-92 ], Form::Options.search("projects", "natal cardápio").map(&:value)
    assert_equal "Reforma da loja", Form::Options.search("projects", "reforma").first.label
    assert Form::Options.search("deliverables", "proj-91.1").map(&:value).include?("PROJ-91.1")
  end

  test "narrows the deliverables to a project's, and ignores a project it does not hold" do
    assert Form::Options.search("deliverables", "", project: "PROJ-91").all? { it.value.start_with?("PROJ-91.") }
    assert Form::Options.search("deliverables", "", project: "PROJ-92").none? { it.value.start_with?("PROJ-91.") }
    assert_empty Form::Options.search("deliverables", "", project: "PROJ-999")
  end

  test "finds areas by their slug and name" do
    assert_includes Form::Options.search("areas", "producao").map(&:value), "producao"
    assert_includes Form::Options.search("areas", "PRODUÇÃO").map(&:value), "producao"
  end

  test "gives at most eight, and refuses a source it does not know" do
    acting_as(:owner) { 10.times { |n| Person.add(name: "Padeiro Teste #{(97 + n).chr}") } }

    assert_equal 8, Form::Options.search("people", "padeiro").size
    assert_raises(ArgumentError) { Form::Options.search("wins", "x") }
  end

  test "offers the plan's goals by code or title, with the horizon as the hint" do
    options = Form::Options.search("goals", "sustos")

    assert_equal [ "GOAL-91" ], options.map(&:value)
    assert_equal [ "2027-03-31" ], options.map(&:hint)
    assert_includes Form::Options.search("goals", "parceria").map(&:value), "GOAL-92"
  end

  test "offers the processes extension's records only while it is on, active ones first" do
    assert_empty Form::Options.search("processes", ""), "off, no options: the link is set only while the extension is on"

    acting_as(:owner) { extensions(:processes).turn_on }
    options = Form::Options.search("processes", "")

    assert_includes options.map(&:value), "PROC-0091"
    assert options.map(&:hint).all?

    acting_as(:owner) { extensions(:processes).turn_off }
    assert_empty Form::Options.search("processes", "")
  end

  test "reads a hostile query as text: a regular expression, a quote, emoji and U+2028" do
    [ ".*", "(", "'; drop table people; --", "📅", "a\u2028b", "%", "\\" ].each do |query|
      assert_nothing_raised { Form::Options.search("people", query) }
      assert_nothing_raised { Form::Options.search("projects", query) }
    end
  end

  test "labels the values already chosen, in the order given, and keeps one no record has" do
    chosen = Form::Options.find("people", [ "marina-demo", "ninguem", "" ])

    assert_equal [ "Marina-demo", "ninguem" ], chosen.map(&:label)
    assert_equal %w[ marina-demo ninguem ], chosen.map(&:value)
    assert_equal [ "PROJ-91" ], Form::Options.find("projects", "proj-91").map(&:value)
  end

  # The Ligar picker's source (P3-11c): the inbox's and the processed originals by their file's name or code, the
  # newest capture first, never a descartado, and never the whole table.
  test "offers the inbox's and the processed originals by file name or code, the newest capture first" do
    options = Form::Options.search("originals", "")

    assert_equal %w[ SRC-0904 SRC-0905 SRC-0901 SRC-0903 SRC-0902 ], options.map(&:value), "newest capture first"
    slack = options.first
    assert_equal [ "SRC-0904", "slack-forno-e-farinha.md", "Slack · na caixa de entrada" ], [ slack.value, slack.label, slack.hint ]
    assert_equal "reunião · processado", options.find { it.value == "SRC-0901" }.hint

    assert_equal [ "SRC-0902" ], Form::Options.search("originals", "reforma").map(&:value), "by the file's name"
    assert_equal [ "SRC-0901" ], Form::Options.search("originals", "REUNIÃO").map(&:value), "folded, as names are"
    assert_equal [ "SRC-0905" ], Form::Options.search("originals", "0905").map(&:value), "by the code's number"

    acting_as(:owner) { originals(:manual_forno).discard(reason: "ruído") }
    assert_not_includes Form::Options.search("originals", "manual").map(&:value), "SRC-0905", "a descartado is no document to link"
  end

  test "reads the originals newest first and bounded on a keystroke, and still finds an older one by its code" do
    statements = []
    read = ->(event) { statements << event.payload[:sql] unless event.payload[:name] == "SCHEMA" }

    older = ActiveSupport::Notifications.subscribed(read, "sql.active_record") do
      Form::Options.search("originals", "")
      Form::Options.find("originals", "src-901").sole
    end

    reads = statements.grep(/FROM "originals"/)
    assert_equal 2, reads.size, "one read for the list, one for the code"
    assert_match(/\A\s*SELECT.*FROM "originals" WHERE .*ORDER BY "originals"\."captured_at" DESC, "originals"\."id" DESC LIMIT \?\z/, reads.first,
      "the newest capture first, and bounded (a LIMIT bind, PICKER_ROWS): a keystroke never reads the whole table")
    assert_match(/WHERE "originals"\."code" = /, reads.last, "a code is one find, not the list")
    assert_equal [ "SRC-0901", "reuniao-da-obra.md" ], [ older.value, older.label ], "so an older original is still found by its code"
    assert_equal [ "https://exemplo.com/x" ], Form::Options.find("originals", "https://exemplo.com/x").map(&:value), "a ref no original has stays as written"
  end

  test "finds an original past the newest ones by its code, typed whole in any form" do
    stub_const(Form::Options, :PICKER_ROWS, 1) do
      assert_equal %w[ SRC-0904 ], Form::Options.search("originals", "").map(&:value), "the list holds the newest alone"
      assert_equal %w[ SRC-0902 ], Form::Options.search("originals", "src-902").map(&:value)
      assert_equal %w[ SRC-0902 ], Form::Options.search("originals", " SRC-0902 ").map(&:value)
    end

    acting_as(:owner) { originals(:manual_forno).discard(reason: "ruído") }
    assert_empty Form::Options.search("originals", "SRC-0905"), "a descartado is no document to link, by its code either"
  end

  # What Ligar takes besides an original, and the only thing it can watch: without it Vigiar could never be answered yes.
  test "offers the address the owner pasted when no original answers to it, whole, and nothing that is not one" do
    url = "https://docs.google.com/document/d/1AbCdEfGhIjKlMnOpQrStUvWxYz/edit?usp=sharing&x=#{"a" * 200}"
    drive_id = "1AbCdEfGhIjKlMnOpQrStUvWxYz0123"

    assert_equal [ [ url, url, "ligar este endereço" ] ], Form::Options.search("originals", " #{url}\n").map { it.to_h.values }
    assert_equal [ drive_id ], Form::Options.search("originals", drive_id).map(&:value)

    assert_empty Form::Options.search("originals", "https://exemplo.com/#{"ã" * 1_000}"), "the cap is in bytes"
    longest = "https://exemplo.com/".ljust(DocLink::REF_MAX, "a")
    assert_equal [ longest ], Form::Options.search("originals", longest).map(&:value)
    [ "#{longest}a", "javascript:alert(1)", "data:text/html,<b>", "file:///etc/passwd", "forno-que-nao-existe", "https://", "https://a b",
      "https://a\u2028b", "https://a\u0085b", "" ].each do |text|
      assert_not_includes Form::Options.search("originals", text).map(&:value), text, "#{text.first(40).inspect} is no address"
    end
  end

  test "knows whether the text already is someone, so nova pessoa is offered only for a stranger" do
    assert Form::Options.known_person?("Marina-demo")
    assert Form::Options.known_person?("sônia-DEMO")
    assert_not Form::Options.known_person?("Fulana de Tal")
    assert_not Form::Options.known_person?("marina")
  end
end
