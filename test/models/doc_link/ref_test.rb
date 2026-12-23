require "test_helper"

# DocLink::Ref's two questions, whose safe sides are opposite: what is certainly one document (else both links stay) and
# what may be one (else an agent alone may link it).
class DocLink::RefTest < ActiveSupport::TestCase
  ID = "1AbCdEfGhIjKlMnOp"
  DOC = "https://docs.google.com/document/d/#{ID}/edit"
  EMAIL, OTHER_EMAIL = "FMfcgzQXJWDsKmvPLNdbTRGvBcDfGhJk", "FMfcgzQXKDkLmNpQrStVwXzBcDfGhJkL"
  NOTE, OTHER_NOTE = "1Y0Nek_bR7dQxWv3mKpLzTgHs", "1Zq4pTnC-8sVyJf2hGdRwXkMb"
  OUTLOOK, OTHER_OUTLOOK = "AAMkAGI2TG93AAA0bcdefgh", "AAMkAGI2TG93BBB0bcdefgh"

  CERTAIN = {
    [ :original, "SRC-0901" ] => [ "SRC-0901", "src-0901", "SRC-901", " SRC-0901 ", "src-000901", "\u200BSRC-0901", "SRC\u20110901", "ＳＲＣ-０９０１",
      "/documentos/SRC-0901", "http://127.0.0.1:3000/documentos/src-901?x=1", "http://localhost/documentos/SRC-0901" ],
    [ :drive, ID ] => [ ID, DOC, "https://docs.google.com/document/d/#{ID}/view?usp=sharing#heading=h.1", "https://docs.google.com/document/u/1/d/#{ID}/edit",
      "https://docs.google.com/a/padaria.com/document/d/#{ID}", "HTTPS://DOCS.GOOGLE.COM/document/d/#{ID}/", "https://drive.google.com/drive/folders/#{ID}",
      "https://drive.google.com/open?id=#{ID}", "https://drive.google.com/uc?export=download&id=#{ID}", "https://drive.google.com/file/d/#{ID}/view",
      "https://drive.usercontent.google.com/download?id=#{ID}&export=download", "https://docs.google.com/viewer?srcid=#{ID}&pid=explorer",
      "docs.google.com/spreadsheets/d/#{ID}", "https://docs.google.com/document/d/%31AbCdEfGhIjKlMnOp/edit",
      "https://www.google.com/url?q=https%3A%2F%2Fdocs.google.com%2Fdocument%2Fd%2F#{ID}%2Fedit&sa=D",
      "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fdocs.google.com%2Fdocument%2Fd%2F#{ID}", "\u200B#{ID}" ],
    [ :page, "https://padaria.com/a%C3%A7o?x=1&y=2".sub("%C3%A7", "ç") ] => [ "https://padaria.com/aço?x=1&y=2", "HTTPS://Padaria.COM:443/%61%c3%a7o?x=1&y=2",
      "https://www.google.com/url?q=https%3A%2F%2Fpadaria.com%2Fa%25C3%25A7o%3Fx%3D1%26y%3D2&sa=D" ],
    [ :page, "https://padaria.com/" ] => [ "https://padaria.com", "https://padaria.com/#" ]
  }.freeze

  # One document, or maybe two: both links stay, and an agent alone is asked to ask.
  IN_DOUBT = [
    [ "https://padaria.com/a", "https://padaria.com/a#fim" ], [ "https://app.padaria.com/#pedido-12", "https://app.padaria.com/#pedido-13" ],
    [ "https://padaria.com/#/pedidos", "https://padaria.com/#/fornos" ], [ "https://padaria.com/a", "http://padaria.com/a" ],
    [ "https://padaria.com/a", "https://www.padaria.com/a/" ], [ "https://padaria.com/a", "padaria.com/a" ], [ "https://padaria.com/a", "//padaria.com/a" ],
    [ "https://padaria.com/a", "https://padaria.com/a?gclid=1&utm_source=chat" ], [ "https://padaria.com/a?x=1&y=2", "https://padaria.com/a?y=2&x=1" ],
    [ "https://padaria.com/a%2Fb", "https://padaria.com/a/b" ], [ "https://padaria.com/?q=a+b", "https://padaria.com/?q=a%20b" ],
    [ "https://ana:x#{"@"}padaria.com/caixa", "https://padaria.com/caixa" ], [ "Forno.md", "forno.md" ], [ "A-12", "TASK-0012" ],
    [ ID, "https://drive.google.com/open?ID=#{ID}" ], [ ID, "https://docs.google.com/document/d%2F#{ID}" ], [ ID, "https://docs.google.com/document/d/%2531AbCdEfGhIjKlMnOp" ],
    [ ID, "https://drive.google.com/open?usp=x&amp;id=#{ID}" ], [ DOC, "https://jira.padaria.com/browse/PAO-1?src=#{DOC}" ],
    [ "SRC-0901", "https://brain.padaria.com/documentos/SRC-0901" ], [ "SRC-0901", "SRC 901" ], [ "SRC-0901", "documentos/SRC-0901/arquivo" ],
    [ "https://mail.google.com/mail/u/0/#inbox/#{EMAIL}", "https://mail.google.com/mail/u/1/#label/Forno/#{EMAIL}?compose=new" ],
    [ "https://mail.google.com/mail/u/0/#inbox/#{EMAIL}", "https://mail.google.com/mail/u/0/#inbox/18c5f0a1b2c3d4e5" ],
    [ "https://mail.google.com/mail/u/0/#inbox/AAA", "https://mail.google.com/mail/u/0/#inbox/BBB" ],
    [ "https://keep.google.com/#NOTE/#{NOTE}", "https://keep.google.com/u/0/#LIST/#{NOTE}" ],
    [ "https://outlook.office.com/mail/inbox/id/#{OUTLOOK}%3D", "https://outlook.office365.com/owa/?ItemID=#{OUTLOOK}%3D".sub("office365", "office") ]
  ].freeze

  # Two documents, by either question: a link of one says nothing of the other.
  APART = [
    [ "SRC-0901", "SRC-0902" ], [ ID, ID.downcase ], [ "https://padaria.com/a", "https://padaria.com/A" ], [ "https://padaria.com/a", "https://padaria.com/b" ],
    [ "https://padaria.com/a?id=abcdefghijkl", "https://padaria.com/b?id=abcdefghijkl" ], [ "https://padaria.com/d/abcdefghijkl", "abcdefghijkl" ],
    [ "https://notdocs.google.com.br/document/d/#{ID}", ID ], [ "https://padaria.com:8080/a", "https://padaria.com/a" ],
    [ "https://padaria.com/a%E7o.pdf", "https://padaria.com/ao.pdf" ], [ "https://padaria.com/relat%F3rio.pdf", "https://padaria.com/relat%F5rio.pdf" ],
    [ "https://a.com.br/documentos/A-12", "https://b.com.br/documentos/A-12" ], [ "https://a.com.br/documentos/A-12", "TASK-0012" ],
    [ "https://drive.google.com/drive/my-drive", "https://drive.google.com/drive/recent" ],
    [ "https://mail.google.com/mail/u/0/#inbox/#{EMAIL}", "https://mail.google.com/mail/u/0/#inbox/#{OTHER_EMAIL}" ],
    [ "https://mail.google.com/mail/u/0/#inbox/18c5f0a1b2c3d4e5", "https://mail.google.com/mail/u/0/#all/18c5f0a1b2c3d4e6" ],
    [ "https://keep.google.com/#NOTE/#{NOTE}", "https://keep.google.com/#NOTE/#{OTHER_NOTE}" ],
    [ "https://outlook.office.com/mail/inbox/id/#{OUTLOOK}", "https://outlook.office.com/mail/inbox/id/#{OTHER_OUTLOOK}" ]
  ].freeze

  test "reads every spelling that is certainly a document's as that one" do
    CERTAIN.each do |identity, spellings|
      spellings.each { assert_equal identity, DocLink::Ref.identity(it), it }
    end
  end

  test "in doubt keeps two links, and takes one for what the owner took off" do
    both_ways(IN_DOUBT) do |one, other|
      assert_not DocLink::Ref.certainly_same?(one, other), "certainly: #{one} and #{other}"
      assert DocLink::Ref.possibly_same?(one, other), "possibly: #{one} and #{other}"
    end
  end

  test "keeps apart two documents by both questions" do
    both_ways(APART) do |one, other|
      assert_not DocLink::Ref.certainly_same?(one, other), "certainly: #{one} and #{other}"
      assert_not DocLink::Ref.possibly_same?(one, other), "possibly: #{one} and #{other}"
    end
  end

  # Addresses put together from parts, each beside spellings of it, near ones and far ones: the strict answer is never
  # yes where the broad one is no, and both answer the same whichever comes first.
  test "never calls certainly the same what is not possibly the same" do
    random = Random.new(71)
    refs = Array.new(260) { made_up(random) } + CERTAIN.values.flatten + IN_DOUBT.flatten + APART.flatten
    certain = 0

    refs.uniq.combination(2) do |one, other|
      strict = DocLink::Ref.certainly_same?(one, other)
      broad = DocLink::Ref.possibly_same?(one, other)
      certain += 1 if strict
      assert broad, "certainly one, and not possibly: #{one} and #{other}" if strict
      assert_equal broad, DocLink::Ref.possibly_same?(other, one), "#{one} and #{other}" if random.rand < 0.02
    end
    assert_operator certain, :>, 200, "too few pairs were the same document to prove anything"
  end

  test "reads any text without failing, and soon" do
    [ nil, "", "%", "%zz", "https://", "https://[::1]/a", "%ff%fe", "\xff".b, "javascript:alert(1)", "https://a/%E2%80%8B", "docs.google.com/" * 125,
      "docs.google.com/#{"?id=" * 490}", "docs.google.com/#{"/d/a" * 490}", "https://#{"a." * 990}", "https://x.com/?#{"a&" * 990}", "%25" * 666,
      "https://www.google.com/url?q=" * 60, "https://mail.google.com/##{"/a" * 980}", "https://outlook.live.com/#{"/id/AAMk" * 220}" ].each do |text|
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      assert DocLink::Ref.possibly_same?(text, text), text.inspect
      assert DocLink::Ref.certainly_same?(text, text), text.inspect
      assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 1, "#{text.to_s.first(40)} took too long"
    end
  end

  private
    def both_ways(pairs)
      pairs.each { |one, other| yield one, other; yield other, one }
    end

    def made_up(random)
      pick = ->(*choices) { choices.sample(random:) }
      case random.rand(5)
      when 0 then pick["src", "SRC", " Src"] + pick["-", "\u2011", " "] + pick["1", "01", "0001", "2"]
      when 1 then pick["https://docs.google.com/document", "docs.google.com/file", "https://drive.google.com"] + pick["/d/", "/folders/", "/open?id=", "/open?ID="] + pick["abcdefghij", "%61bcdefghij", "ABCDEFGHIJ"] + pick["", "/edit", "#a"]
      when 2 then "https://mail.google.com/mail/u/#{random.rand(2)}/#" + pick["inbox", "all"] + "/" + pick[EMAIL, OTHER_EMAIL, "18c5f0a1b2c3d4e5", "x"]
      when 3 then "https://www.google.com/url?q=" + pick["https%3A%2F%2Fpadaria.com%2Fa", "https%3A%2F%2Fdocs.google.com%2Fdocument%2Fd%2Fabcdefghij", "a"] + pick["", "&sa=D"]
      else
        pick["https://", "http://", "HTTPS://", ""] + pick["padaria.com", "Padaria.com", "www.padaria.com", "padaria.com:443"] + pick["", "/", "/a", "/%61", "/a/", "/%E7", "/ç", "/%C3%A7"] +
          pick["", "", "?x=1", "?x=1&y=2", "?y=2&x=1", "?utm_id=1"] + pick["", "", "#", "#a", "#/b"]
      end
    end
end
