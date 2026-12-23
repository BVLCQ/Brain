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
    [ ID, ID.downcase ], [ "contrato-forno-2026", "Contrato-Forno-2026" ], [ ID, "https://docs.google.com/document/create?id=#{ID}" ],
    [ ID, "https://lh3.googleusercontent.com/d/#{ID}=w1000" ]
  ].freeze

  # Every host and shape under which one item of a mailbox is reached. Each may be any other of its line, and none may be
  # the other item of the same place.
  REACHED = {
    [ EMAIL, OTHER_EMAIL ] => %w[ https://mail.google.com/mail/u/0/#inbox/%s https://mail.google.com/mail/u/1/#all/%s https://mail.google.com/mail/#search/forno+a+lenha/%s
      https://mail.google.com/mail/u/0/#label/Forno/%s?projector=1 https://mail.google.com./mail/u/0/#inbox/%s mail.google.com/mail/u/0/#inbox/%s http://mail.google.com/mail/u/0/#sent/%s
      https://mail.google.com:443/mail/u/0/#inbox/%s https://mail.google.com/a/padaria.com/#inbox/%s https://gmail.com/#inbox/%s https://www.gmail.com/#inbox/%s https://googlemail.com/#inbox/%s
      https://mail.googlemail.com/mail/u/0/#inbox/%s https://MAIL.GOOGLE.COM/mail/u/0/#inbox/%s ],
    %w[ 18c5f0a1b2c3d4e5 18c5f0a1b2c3d4e6 ] => %w[ https://mail.google.com/mail/u/0/#inbox/%s https://mail.google.com/mail/u/0/?ui=2&view=btop&th=%s&search=all https://mail.google.com/mail?message_id=%s ],
    %w[ 1793847562910384756 1793847562910384757 ] => %w[ https://mail.google.com/mail/u/0/?view=pt&search=all&permthid=thread-f:%s https://mail.google.com/mail/u/0/popout?ver=1&th=%%23thread-f%%3A%s&cvid=1 ],
    %w[ AAAAhQm3xYz AAAAhQm3xYw ] => %w[ https://chat.google.com/room/%s https://chat.google.com/dm/%s https://mail.google.com/chat/u/0/#chat/space/%s https://mail.google.com/mail/u/0/#chat/space/%s
      https://chat.google.com/u/0/app/chat/%s https://chat.google.com/room/%s/k9d8f7g6h5j ],
    [ NOTE, OTHER_NOTE ] => %w[ https://keep.google.com/#NOTE/%s https://keep.google.com/u/0/#LIST/%s https://keep.google.com./#NOTE/%s https://drive.google.com/keep/#NOTE/%s keep.google.com/u/1/#NOTE/%s/ ],
    %w[ 17a1b2c3d4e.9f8e7d6c5b4a3210 17a1b2c3d4e.9f8e7d6c5b4a3211 ] => %w[ https://keep.google.com/#NOTE/%s https://keep.google.com/u/0/#LIST/%s ],
    [ OUTLOOK, OTHER_OUTLOOK ] => %w[ https://outlook.office.com/mail/inbox/id/%s https://outlook.office.com/mail/inbox/id/%s%%3D https://outlook.office365.com/owa/?ItemID=%s%%3D&exvsurl=1&viewmodel=ReadMessageItem
      https://outlook.live.com/mail/0/inbox/id/%s https://outlook.cloud.microsoft/mail/deeplink/read/%s https://outlook.office365.us/mail/id/%s https://outlook.com/owa/?itemid=%s https://www.outlook.com/mail/id/%s
      https://outlook.office.com./mail/id/%s https://outlook.office.com/calendar/item/%s outlook.office.com/mail/id/%s
      https://nam02.safelinks.protection.outlook.com/?url=https%%3A%%2F%%2Foutlook.office.com%%2Fmail%%2Finbox%%2Fid%%2F%s&data=05 ],
    %w[ AAQkAGI2TG93AAA0bcdefgh AAQkAGI2TG93BBB0bcdefgh ] => %w[ https://outlook.office.com/mail/inbox/id/%s https://outlook.cloud.microsoft/mail/inbox/id/%s ],
    %w[ AAMkAGI2TG93-AA_bcdefgh AAMkAGI2TG93-BB_bcdefgh ] => %w[ https://outlook.office.com/mail/id/%s ]
  }.freeze

  # Two documents, by either question: a link of one says nothing of the other.
  APART = [
    [ "SRC-0901", "SRC-0902" ], [ "https://padaria.com/a", "https://padaria.com/A" ], [ "https://padaria.com/a", "https://padaria.com/b" ],
    [ "https://padaria.com/a?id=abcdefghijkl", "https://padaria.com/b?id=abcdefghijkl" ], [ "https://padaria.com/d/abcdefghijkl", "abcdefghijkl" ],
    [ "https://notdocs.google.com.br/document/d/#{ID}", ID ], [ "https://padaria.com:8080/a", "https://padaria.com/a" ],
    [ "https://padaria.com/a%E7o.pdf", "https://padaria.com/ao.pdf" ], [ "https://padaria.com/relat%F3rio.pdf", "https://padaria.com/relat%F5rio.pdf" ],
    [ "https://a.com.br/documentos/A-12", "https://b.com.br/documentos/A-12" ], [ "https://a.com.br/documentos/A-12", "TASK-0012" ],
    [ "https://drive.google.com/drive/my-drive", "https://drive.google.com/drive/recent" ],
    [ "https://jira.padaria.com/browse/PAO-1?voltar=https://mail.google.com/mail/", "https://mail.google.com/mail/u/0/#inbox/#{EMAIL}" ],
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

  test "finds one item of a mailbox under every host and shape, and never another item" do
    REACHED.each do |(item, other), shapes|
      ours, theirs = [ item, other ].map { |id| shapes.map { |shape| format(shape, id) } }

      both_ways(ours.combination(2)) { |one, two| assert DocLink::Ref.possibly_same?(one, two), "possibly: #{one} and #{two}" }
      both_ways(ours.product(theirs)) do |one, two|
        assert_not DocLink::Ref.possibly_same?(one, two), "possibly: #{one} and #{two}"
        assert_not DocLink::Ref.certainly_same?(one, two), "certainly: #{one} and #{two}"
      end
    end
    assert DocLink::Ref.possibly_same?("https://outlook.office.com/mail/id/AAMkAGI2TG93-AA_bcdefgh", "https://outlook.office365.com/owa/?ItemID=AAMkAGI2TG93%2BAA%2Fbcdefgh"), "the two alphabets of an id"
  end

  test "keeps a chat, an email, a note and a message of Outlook's apart" do
    [ "https://mail.google.com/chat/u/0/#chat/space/AAAAhQm3xYz", "https://mail.google.com/mail/u/0/#inbox/#{EMAIL}", "https://keep.google.com/#NOTE/#{NOTE}",
      "https://outlook.office.com/mail/id/#{OUTLOOK}", "https://mail.google.com.padaria.com/#inbox/#{EMAIL}" ].combination(2) do |one, other|
      assert_not DocLink::Ref.possibly_same?(one, other), "#{one} and #{other}"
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
    refs = Array.new(260) { made_up(random) } + CERTAIN.values.flatten + IN_DOUBT.flatten + APART.flatten + REACHED.flat_map { |ids, shapes| shapes.map { format(it, ids.first) } }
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
      "https://www.google.com/url?q=" * 60, "https://mail.google.com/##{"/a" * 980}", "https://outlook.live.com/#{"/id/AAMk" * 220}",
      "https://" * 250, "https://mail.google.com/#{"?th=a" * 320}", "https://chat.google.com/#{"#chat/" * 320}", "%68ttps://" * 200 ].each do |text|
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
