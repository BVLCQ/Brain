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

  test "looks at each folder once, however many names the repository gives it" do
    leaf = [ "tree", "100644 README.md\0".b + [ "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391" ].pack("H*") ]
    name = ->((kind, text)) { OpenSSL::Digest.hexdigest("SHA1", "#{kind} #{text.bytesize}\0".b + text) }
    wide = ->(inner) { [ "tree", (1..400).map { "40000 #{format("%03d", it)}\0".b + [ name.(inner) ].pack("H*") }.join ] }
    trees = [ leaf, wide.(leaf) ].then { it + [ wide.(it.last) ] }
    commit = [ "commit", "tree #{name.(trees.last)}\n\noi\n".b ]
    head = "#{name.(commit)} HEAD\n"
    stub_request(:post, "#{URL}.git/git-upload-pack").to_return({ body: format("%04x%s0000", head.bytesize + 4, head) }, { body: answer_with(pack_of(*trees, commit)) })
    looked = 0
    original = Extension::Commit::Pack.instance_method(:entries)
    Extension::Commit::Pack.define_method(:entries) { |tree| (looked += 1) && original.bind_call(self, tree) }
    in_store { assert_equal :offer_none, refused { take(URL) }.reason }
    assert_equal 3, looked
  ensure
    Extension::Commit::Pack.define_method(:entries, original) if original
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
      assert_equal [ "2.0.0", true, true ], [ newer.facts["version"], newer.again?, newer.back_on? ], "the address he writes again is read as it is now, and the dialog says it"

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

    def take(url) = in_person { Extension::Offer.take(url) }
    def press(offer) = in_person { offer.installation(shown: offer.shown).call }
    def refused(&) = assert_raises(Brain::Extensions::Refused, &)
end
