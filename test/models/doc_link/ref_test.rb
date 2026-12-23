require "test_helper"

# DocLink::Ref: the one form in which two spellings of one document are the same, and where another document begins.
class DocLink::RefTest < ActiveSupport::TestCase
  ID = "1AbCdEfGhIjKlMnOp"

  SPELLINGS = {
    "SRC-0901" => [ "src-0901", "SRC-901", " SRC-0901 ", "src-000901", "\u200BSRC-0901", "SRC\u20110901", "ＳＲＣ-０９０１", "/documentos/SRC-0901",
      "http://127.0.0.1:3000/documentos/src-901?x=1" ],
    "drive:#{ID}" => [ ID, "https://docs.google.com/document/d/#{ID}/edit", "https://docs.google.com/document/d/#{ID}/view?usp=sharing#heading=h.1",
      "https://docs.google.com/document/u/1/d/#{ID}/edit", "https://docs.google.com/a/padaria.com/document/d/#{ID}", "HTTPS://DOCS.GOOGLE.COM/document/d/#{ID}/",
      "https://drive.google.com/open?id=#{ID}", "https://drive.google.com/open?ID=#{ID}", "https://drive.google.com/open?usp=x&amp;id=#{ID}",
      "https://drive.google.com/uc?export=download&id=#{ID}", "https://drive.google.com/file/d/#{ID}/view", "docs.google.com/spreadsheets/d/#{ID}",
      "https://docs.google.com/document/d/%31AbCdEfGhIjKlMnOp/edit", "https://docs.google.com/document/d%2F#{ID}", "https://docs.google.com/document/d/%2531AbCdEfGhIjKlMnOp",
      "https://www.google.com/url?q=https%3A%2F%2Fdocs.google.com%2Fdocument%2Fd%2F#{ID}%2Fedit&sa=D", "\u200B#{ID}" ],
    "https://padaria.com/a?x=1&y=2" => [ "https://padaria.com/a?x=1&y=2", "HTTP://Padaria.COM:80/a/?y=2&x=1#fim", "https://voce:x#{"@"}padaria.com./%61?x=1&y=2&utm_source=chat" ]
  }.freeze

  test "reads every spelling of a document as the same one" do
    SPELLINGS.each do |canonical, spellings|
      spellings.each { assert_equal canonical, DocLink::Ref.canonical(it), it }
    end
  end

  test "keeps apart what is another document, or may be" do
    [
      [ "SRC-0901", "SRC-0902" ], [ ID, ID.downcase ], [ "https://padaria.com/a", "https://padaria.com/A" ], [ "https://padaria.com/a?id=abcdefghijkl", "https://padaria.com/b?id=abcdefghijkl" ],
      [ "https://padaria.com/d/abcdefghijkl", "abcdefghijkl" ], [ "https://notdocs.google.com.br/document/d/#{ID}", ID ], [ "https://padaria.com/#/pedidos", "https://padaria.com/#/fornos" ],
      [ "https://padaria.com/a%2Fb", "https://padaria.com/a/b" ], [ "https://padaria.com/?q=a%26b=1", "https://padaria.com/?q=a&b=1" ], [ "https://padaria.com:8080/a", "https://padaria.com/a" ],
      [ "Forno.md", "forno.md" ]
    ].each { |one, other| assert_not DocLink::Ref.same?(one, other), "#{one} and #{other}" }
  end

  test "reads any text without failing" do
    [ nil, "", "%", "%zz", "https://", "https://[::1]/a", "%ff%fe", "\xff".b, "javascript:alert(1)", "https://a/%E2%80%8B" ].each do |text|
      assert_kind_of String, DocLink::Ref.canonical(text), text.inspect
    end
  end
end
