require "test_helper"
require "support/store_fixtures"

# A package nobody checked, from the Git address he gave (P7-06b, ADR-0030 item 56): a real repository, answered by git's own words. No
# host is asked, and no name is looked up: the tests say where each leads (HostNames).
class Extension::OfferRepositoryTest < ActiveSupport::TestCase
  include StoreFixtures

  HOST = "git.forno-demo.com"
  URL = "https://#{HOST}/heitor-demo/pedidos"

  setup { HostNames.leads[HOST] = HostNames::PUBLIC }

  test "asks which commit the repository is at, shows it and pins it, and installs that one whatever comes after" do
    sha = publish(subdir: "extensao")
    in_store do
      offer = take("#{URL}.git/")
      assert_equal [ sha, "extensao", { "from" => "git", "url" => URL }, %w[ Pedido ] ], [ offer.commit, offer.inside, offer.place, offer.records ]
      assert_equal [ [ "extensions.repository", HOST, "none" ] ] * 2, EgressEntry.order(:id).pluck(:purpose, :host, :payload_class)

      publish(subdir: "extensao") { write_records(manifest: { "reads" => %w[ transcripts ] }) }
      extension = press(offer)
      assert_equal [ "git", sha, offer.facts["digest"], false ], extension.reload.then { [ it.source, it.pinned_commit, it.content_digest, it.enabled ] }
      assert_equal URL, extension.events.sole.particulars["url"]
      assert_equal 2, EgressEntry.count, "his press asks nothing of anybody"
    end
  end

  test "goes to the very address that was judged, and to none that leads to this machine or to his network" do
    publish
    in_store do
      [ HostNames::PRIVATE, [ HostNames::PUBLIC, HostNames::PRIVATE ], "127.0.0.1", "::1", "fd00::1" ].each do |leads| # secret-scan: allow
        HostNames.leads[HOST] = leads
        refusal = assert_raises(Outbound::Refused, leads.inspect) { take(URL) }
        assert_equal :private_address, refusal.reason
      end
      assert_not_requested :any, /./
      assert_empty offered.glob("*")
    end
  end

  test "takes an https address of the internet and no other, and asks nothing of one it does not take" do
    in_store do
      [ "http://#{HOST}/a/b", "ssh://git@#{HOST}/a/b", "git@#{HOST}:a/b.git", "git://#{HOST}/a/b", "file:///etc", "ext::sh -c x", "https://#{HOST}", "https://#{HOST}/", "https://#{HOST}:8443/a/b", "https://heitor@#{HOST}/a/b",
        "https://heitor:segredo@#{HOST}/a/b", "https://#{HOST}/a/b?x=1", "https://#{HOST}/a/b#c", "https://#{HOST}/a/../b", "https://#{HOST}/a/%2e%2e/b", "https://#{HOST}/a//b", "https://localhost/a/b", "https://padaria.local/a/b",
        "https://127.0.0.1/a/b", "https://[::1]/a/b", "https://#{127 << 24 | 1}/a/b", "https://xn--forno-demo.com/a/b", "https://forn\u043E-demo.com/a/b", "https://#{HOST}/a/b\nhttps://x.forno-demo.com/c", "https://#{HOST}/#{"a" * 300}" ].each do |address| # secret-scan: allow
        reason = refused { take(address) }.reason
        assert_includes address.start_with?("ext::") ? %i[ offer_relative ] : %i[ offer_address ], reason, address
      end
      assert_empty HostNames.asked
      assert_empty EgressEntry.all
    end
  end

  test "says that an address gave no repository, follows no redirect, and says when nobody answered" do
    in_store do
      { { status: 404 } => :offer_no_repository, { status: 401 } => :offer_no_repository, { status: 302, headers: { "Location" => "https://x.forno-demo.com/" } } => :offer_no_repository,
        { status: 200, body: "<html>oi</html>" } => :offer_no_repository, { status: 200, body: "0000" } => :offer_no_repository, { status: 200, body: "x" * 70.kilobytes } => :install_too_large }.each do |answer, reason|
        stub_request(:post, "#{URL}.git/git-upload-pack").to_return(answer)
        assert_equal reason, refused { take(URL) }.reason, answer.inspect.first(80)
      end
      stub_request(:post, "#{URL}.git/git-upload-pack").to_timeout
      assert_equal :install_unreachable, refused { take(URL) }.reason
      HostNames.leads[HOST] = SocketError.new("no such name")
      assert_equal :install_unreachable, refused { take(URL) }.reason
    end
  end

  test "finds the one package of the repository, at its top or two folders down, and none when there is none or more than one" do
    in_store do
      { "." => nil, "extensao" => "extensao", "pacotes/pedidos" => "pacotes/pedidos" }.each_with_index do |(subdir, inside), n|
        url = "#{URL}-#{n}"
        publish(url, subdir:, beside: subdir == "." ? {} : { "README.md" => "oi" })
        offer = take(url)
        assert_equal [ inside, "pedidos_demo" ], [ offer.inside, offer.name ]
      end
      publish("#{URL}-fundo", subdir: "a/b/c")
      assert_equal :offer_none, refused { take("#{URL}-fundo") }.reason
      publish("#{URL}-duas", subdir: "um", beside: { "dois/extension.yml" => "name: outra_demo\n" })
      assert_equal :offer_many, refused { take("#{URL}-duas") }.reason
      publish("#{URL}-topo", subdir: ".", beside: { "rodar.sh" => "oi" })
      assert_equal :package_stray, refused { take("#{URL}-topo") }.reason
    end
  end

  test "takes one at the top with a README, a licence or git's own files beside it, says which, and installs none of them" do
    publish(subdir: ".", beside: { "README.md" => "oi", "LICENSE.txt" => "MIT", ".gitignore" => "tmp" })
    in_store do
      offer = take(URL)
      assert_equal [ nil, %w[ .gitignore LICENSE.txt README.md ] ], [ offer.inside, offer.passed ]
      other = Extension::Offer.new(offer.token, offer.instance_variable_get(:@held).merge("passed" => %w[ README.md ]))
      assert_not_equal offer.shown, other.shown, "his press has back what the dialog said is left out"
      press(offer)
      assert_equal %w[ commands.yml extension.yml locales records.yml ], @packages.join("pedidos_demo").children.map { it.basename.to_s }.sort
      assert_equal %w[ pedidos_demo ], read_packages.packages.keys
    end
  end

  test "looks into each folder once, however many names the repository gives it" do
    leaf = folder_of("README.md" => nil)
    wide = ->(inner) { folder_of((1..400).to_h { [ format("%03d", it), inner ] }) }
    answer_by_hand(leaf, middle = wide.(leaf), wide.(middle))
    looked = Hash.new(0)
    original = Extension::Commit::Pack.instance_method(:entries)
    Extension::Commit::Pack.define_method(:entries) do |tree, &each|
      looked[tree] += 1 if each
      original.bind_call(self, tree, &each)
    end
    in_store { assert_equal :offer_none, refused { take(URL) }.reason }
    assert_equal({ name_of(leaf) => 1, name_of(middle) => 2, name_of(wide.(middle)) => 2 }, looked, "once for a manifest, and once for what is below it")
  ensure
    Extension::Commit::Pack.define_method(:entries, original) if original
  end

  test "keeps nothing of a name longer than any, nor of one tree named thousands of times, however little the repository sent" do
    leaf = folder_of("README.md" => nil)
    many = folder_of([ [ "a", leaf ] ] * 5_000)
    in_store do
      answer_by_hand(leaf, many, folder_of("n" * 256 => many))
      assert_equal :install_unreadable, refused { take(URL) }.reason
      answer_by_hand(leaf, folder_of("n" * 100_000 => leaf))
      assert_equal :install_unreadable, refused { take(URL) }.reason

      answer_by_hand(leaf, many, folder_of("n" * 255 => many))
      assert_equal :offer_none, refused { take(URL) }.reason, "its 5,000 names are of one folder, so they do not count as many"
    end
  end

  test "takes a tree that is none of git's for one it cannot read" do
    in_store do
      [ "\0", " ", "100644", "100644 a", "100644 a\0", "100644 a\0abc", "\0#{"x" * 20}", "100644\0#{"x" * 20}", "x" * 300, "40000 #{"n" * 256}\0#{"x" * 20}" ].each do |text|
        answer_by_hand([ "tree", text.b ])
        assert_equal :install_unreadable, refused { take(URL) }.reason, text.inspect.first(60)
      end
    end
  end

  test "stops looking in a repository with more folders than it looks into, at one level or in all" do
    leaves = (1..6).map { folder_of("#{it}.md" => nil) }
    halves = leaves.each_slice(3).map { |three| folder_of(three.each_with_index.to_h { |leaf, n| [ "f#{n}", leaf ] }) }
    top = folder_of("um" => halves.first, "dois" => halves.last)
    in_store do
      { [ 6, 8 ] => :offer_none, [ 5, 8 ] => :offer_wide, [ 6, 7 ] => :offer_wide }.each do |(widest, most), reason|
        answer_by_hand(*leaves, *halves, top)
        stub_const(Extension::Commit, :WIDEST, widest) { stub_const(Extension::Commit, :MOST, most) { assert_equal reason, refused { take(URL) }.reason, [ widest, most ].inspect } }
      end
    end
  end

  test "reads no tree past the time it has for all of it" do
    leaf = folder_of("README.md" => nil)
    top = folder_of((1..50).to_h { [ it.to_s, leaf ] })
    pack = Extension::Commit::Pack.new(pack_of(leaf, top), deadline: Process.clock_gettime(Process::CLOCK_MONOTONIC) + 0.3)
    read = 0
    assert_raises(Extension::Commit::Pack::Overdue) { pack.entries(name_of(top)).each { (read += 1) && sleep(0.1) } }
    assert_operator read, :<, 10
  end

  test "comes back from the repository at the commit he has, and never at one he was not shown" do
    sha = publish
    in_store do
      press(take(URL))
      turn_on_package
      leave_a_note
      read_packages
      publish { write_records(manifest: { "version" => "2.0.0" }) }
      newer = take(URL)
      assert_equal [ "2.0.0", false, true, true ], [ newer.facts["version"], newer.again?, newer.update?, newer.on? ], "the address he writes again is read as it is now: another version, which is an update"

      git!(repository(URL), "config", "uploadpack.allowAnySHA1InWant", "true")
      offer = in_person { Extension::Offer.again("pedidos_demo") }
      assert_equal [ sha, "1.0.0", true ], [ offer.commit, offer.facts["version"], offer.back_on? ]
      press(offer)
      assert Brain::Extensions.on?("pedidos_demo")
    end
  end

  private
    def publish(repo = URL, subdir: "extensao", beside: { "README.md" => "# Pedidos\n" }, &write)
      folder = away { write ? write.call : write_records }
      beside, folder, subdir = beside.merge(folder.glob("**/*").select(&:file?).to_h { [ it.relative_path_from(folder).to_s, it.binread ] }), folder.join("nada").tap(&:mkpath), "vazia" if subdir == "."
      commit_package(folder, repo:, subdir:, beside:).tap { serve(repo) }
    end

    # Trees written by hand: { name => the tree it leads to, or nil for an empty file }.
    def folder_of(entries)
      empty = "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391"
      [ "tree", entries.map { |name, tree| "#{tree ? "40000" : "100644"} #{name}\0".b + [ tree ? name_of(tree) : empty ].pack("H*") }.join ]
    end

    def name_of((kind, text)) = OpenSSL::Digest.hexdigest("SHA1", "#{kind} #{text.bytesize}\0".b + text)

    # The repository answers with a commit of the last of `trees`.
    def answer_by_hand(*trees)
      commit = [ "commit", "tree #{name_of(trees.last)}\n\noi\n".b ]
      head = "#{name_of(commit)} HEAD\n"
      stub_request(:post, "#{URL}.git/git-upload-pack").to_return({ body: format("%04x%s0000", head.bytesize + 4, head) }, { body: answer_with(pack_of(*trees.uniq, commit)) })
    end

    def take(url) = in_person { Extension::Offer.take(url) }
    def press(offer) = in_person { offer.installation(shown: offer.shown).call }
    def refused(&) = assert_raises(Brain::Extensions::Refused, &)
end
