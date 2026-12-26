require "test_helper"

# What Brain 2 read in a source, as one line (P4-13d): each field whole or not at all, and what did not come named.
class Brain2::SourceWordsTest < ActiveSupport::TestCase
  test "joins the fields that say what is read, in one order, each with a word for it" do
    words = words_of("exclude" => [ "U000001", 42 ], "doc" => "1AbC", "folder" => "9XyZ", "jql" => "project = FORNO", "channel" => "#socios-demo", "cloud" => "forno.example", "mode" => "state",
      "query" => "from:sonia-demo", "user" => "@marina-demo")

    assert_equal "canal #socios-demo; só de @marina-demo; busca from:sonia-demo; JQL project = FORNO; site forno.example; modo state; pasta 9XyZ; documento 1AbC; não ler U000001, 42", words.line
    assert_empty words.left
  end

  test "says nothing where Brain 2 said nothing, and leaves the link to the record that holds it" do
    [ nil, {}, { "channel" => "", "exclude" => [], "link" => "PROC-0001" } ].each { |fields| assert_equal [ nil, [], [] ], words_of(fields).then { [ it.line, it.left, it.narrowing_lost ] }, fields.inspect }
  end

  test "leaves out whole what does not fit, after what must not be read, and names it" do
    long = words_of("jql" => "project = FORNO AND #{"x" * 480}", "folder" => "9XyZ", "exclude" => "U000001")
    assert_equal [ "pasta 9XyZ; não ler U000001", %w[ jql ], %w[ jql ] ], [ long.line, long.left, long.narrowing_lost ]

    # The search would fit alone; what he kept out goes first.
    crowded = words_of("query" => "x" * 480, "exclude" => "U000001")
    assert_equal [ "não ler U000001", %w[ query ] ], [ crowded.line, crowded.left ]

    exact = words_of("query" => "x" * (500 - "busca ".size))
    assert_equal [ 500, [] ], [ exact.line.size, exact.left ]
    assert_equal [ nil, %w[ query ] ], words_of("query" => "x" * (501 - "busca ".size)).then { [ it.line, it.left ] }
  end

  test "names what is no reading of a source, a local folder among them, and what has no text" do
    words = words_of("note" => "as decisões", "path" => "~/Receitas-demo/", "fetch" => "false", "channel" => { "id" => "C1" }, "query" => "\u2028", "exclude" => [ { "id" => "U1" } ])
    assert_equal [ nil, %w[ channel exclude fetch note path query ], %w[ channel exclude query ] ], [ words.line, words.left.sort, words.narrowing_lost.sort ]
  end

  test "takes any field it left for one that narrowed the reading, one it does not know too, but the few that never do" do
    %w[ channel user query jql cloud folder doc exclude labels ].each { |field| assert_equal [ field ], words_of(field => "x" * 600).narrowing_lost }
    %w[ note path fetch mode ].each { |field| assert_equal [ [ field ], [] ], words_of(field => "x" * 600).then { [ it.left, it.narrowing_lost ] } }
  end

  test "writes one line of what holds a break or a hidden character" do
    assert_equal "canal #socios da obra", words_of("channel" => "#socios\u2028da\u200B\nobra").line
  end

  private
    def words_of(fields) = Brain2::SourceWords.new(fields)
end
