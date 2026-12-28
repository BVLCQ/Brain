require "test_helper"
require "support/store_fixtures"

# A package nobody checked, from a folder of his (P7-06b, N-04, R3, R14, ADR-0030 items 54, 55 and 57). A Git address is OfferRepositoryTest's.
class Extension::OfferTest < ActiveSupport::TestCase
  include StoreFixtures, DiskFixtures

  setup { @his = @repositories.join("pasta do dono").tap(&:mkpath) }

  test "installs from a folder of his what the dialog showed, off, with where it came from, and leaves the folder as it was" do
    folder = his { write_records }
    in_store do
      before = files_of(folder)
      offer = take(folder)
      assert_not_includes Extension.pluck(:name), "pedidos_demo"
      assert_not @packages.join("pedidos_demo").exist?
      assert_equal [ "pedidos_demo", %w[ Pedido ], [], { "from" => "folder", "path" => folder.to_s }, nil ], [ offer.name, offer.records, offer.doubts, offer.place, offer.commit ]

      extension = press(offer)
      assert_equal [ "declarative", "folder", "1.0.0", nil, offer.facts["digest"], false ], extension.reload.then { [ it.kind, it.source, it.version, it.pinned_commit, it.content_digest, it.enabled ] }
      assert_equal({ "extension" => "pedidos_demo", "version" => "1.0.0", "digest" => offer.facts["digest"], "from" => "folder", "path" => folder.to_s }, extension.events.sole.particulars)
      turn_on_package
      acting_as(:owner) { assert_equal "PED-0001", add_order.code }
      assert_equal %w[ pedidos_demo ], read_packages.packages.keys
      assert_equal before, files_of(folder)
      assert_empty EgressEntry.all
    end
  end

  test "installs the files that were shown, whatever became of the folder since" do
    folder = his { write_records }
    in_store do
      offer = take(folder)
      his { write_records(manifest: { "reads" => %w[ transcripts ] }) }
      assert_equal offer.facts["digest"], press(offer).content_digest
      assert_empty Brain::Extensions.registry.packages["pedidos_demo"].manifest.reads
    end
  end

  test "refuses a press that has back anything else than what was shown, and an offer that was changed where it waits" do
    folder = his { write_records }
    in_store do
      offer = take(folder)
      other = take(his { write_records(manifest: { "reads" => %w[ transcripts ] }) })
      [ nil, "", "a" * 64, other.shown ].each { |shown| assert_equal :offer_moved, refused { press(offer, shown:) }.reason }

      file = offered.join("#{offer.token}.json")
      held = JSON.parse(file.read)
      { "texts" => { "texts" => held["texts"].merge("commands.yml" => "{}\n") }, "asks" => { "facts" => held["facts"].merge("asks" => { "reads" => %w[ people ] }) }, "place" => { "place" => { "from" => "git", "url" => "https://x.example/y" } } }.each do |what, change|
        file.write(JSON.generate(held.merge(change)))
        changed = Extension::Offer.find(offer.token)
        assert_includes %i[ offer_moved install_digest ], refused { press(changed, shown: offer.shown) }.reason, what
        assert_includes %i[ offer_moved install_digest ], refused { press(changed) }.reason, "#{what}, with its own fingerprint" unless what == "place"
      end
      nothing_installed
    end
  end

  test "is his in person: nobody else reads a folder, nor installs what he was shown" do
    folder = his { write_records }
    in_store do
      offer = take(folder)
      [ { presence: "owner" }, *%i[ agent relay unattended system ].map { PRESENCE_CASES.fetch(it) } ].each do |who|
        Current.set(**who) do
          assert_raises(Brain::Error::ForbiddenPresence) { Extension::Offer.take(folder.to_s) }
          assert_raises(Brain::Error::ForbiddenPresence) { Extension::Offer.again("pedidos_demo") }
          assert_raises(Brain::Error::ForbiddenPresence) { offer.installation(shown: offer.shown).call }
        end
      end
      nothing_installed
    end
  end

  test "reads no folder of Brain's, of the system or of the home's hidden ones, whatever the way to it, nor one that holds them" do
    in_store do
      inside = @packages.join("pedidos_demo").tap(&:mkpath)
      File.symlink(@packages, @his.join("atalho"))
      File.symlink("/usr", @his.join("sistema"))
      [ @packages, inside, kept.tap(&:mkpath), @packages.dirname, Rails.root, Rails.root.join("samples/encomendas"), Rails.root.dirname, "/", "/etc", "~", "~/.claude/pedidos_demo", "~/Library/pedidos_demo",
        @his.join("atalho/pedidos_demo"), @his.join("sistema/share"), "#{@his}/../../#{@packages.basename}/pedidos_demo", inside.to_s.upcase ].each do |place|
        next if place.to_s == inside.to_s.upcase && !File.exist?(place)

        assert_equal :offer_forbidden, refused { take(place) }.reason, place.to_s
      end
    end
  end

  test "says of a folder that is no package that it is none, and nothing of what is in it" do
    in_store do
      { "vazia" => [], "documentos" => [ "contrato da reforma.txt" ], "quase" => [ "extension.yml/dentro.txt", "senhas.txt" ] }.each do |name, files|
        folder = @his.join(name).tap(&:mkpath)
        files.each { |file| folder.join(file).tap { it.dirname.mkpath }.write("segredo") }
        refusal = refused { take(folder) }
        assert_equal :offer_no_package, refusal.reason, name
        assert_no_match(/contrato|senhas|segredo|#{name}/, refusal.message)
      end
      File.symlink("/etc/hosts", @his.join("vazia/extension.yml"))
      assert_equal :offer_no_package, refused { take(@his.join("vazia")) }.reason
    end
  end

  test "follows no link, opens no special file nor one that is Brain's by another name, and takes nothing that is not of a package" do
    in_store do
      { package_link: ->(folder) { File.symlink("/etc/hosts", folder.join("commands.yml")) }, package_stray: ->(folder) { folder.join("rodar.sh").write("oi") }, package_encoding: ->(folder) { folder.join("screens.yml").binwrite("\xFF") },
        package_file_too_big: ->(folder) { folder.join("commands.yml").write("#" * 70.kilobytes) } }.each do |reason, spoil|
        assert_equal reason, refused { take(his { write_package }.tap(&spoil)) }.reason
      end
      folder = his { write_package }
      File.mkfifo(folder.join("records.yml"))
      assert_equal :package_stray, refused { take(folder) }.reason

      folder = his { write_package }
      key = @repositories.join("chave-do-brain").tap { it.write("segredo") }
      File.link(key, folder.join("records.yml"))
      brains = ->(entry) { entry.ino == key.stat.ino }
      original = Original::Drop::Reach.instance_method(:own_file?)
      Original::Drop::Reach.define_method(:own_file?, &brains)
      assert_equal :package_link, refused { take(folder) }.reason
      Original::Drop::Reach.define_method(:own_file?, original)

      File.symlink(folder, @his.join("atalho"))
      %w[ atalho atalho/ atalho/. ].each { |link| assert_equal :offer_link, refused { take(@his.join(link).to_s.then { link.end_with?("/") ? "#{it}/" : @his.to_s + "/" + link }) }.reason, link }
      nothing_installed
    ensure
      Original::Drop::Reach.define_method(:own_file?, original) if original
    end
  end

  test "says what is wrong with an address that names no folder" do
    in_store do
      { "" => :offer_blank, "  " => :offer_blank, "pedidos_demo" => :offer_relative, "C:\\pedidos_demo" => :offer_relative, "/tmp/\u202Eabc" => :offer_invalid, "/tmp/a\u0085b" => :offer_invalid, "/tmp/\xFF" => :offer_invalid,
        "/#{"a" * 2000}" => :offer_invalid, "/#{"a" * 400}" => :offer_no_folder, @his.join("nada").to_s => :offer_no_folder, @his.join("arquivo").tap { it.write("") }.to_s => :offer_no_folder }.each do |text, reason|
        assert_equal reason, refused { take(text) }.reason, text.inspect
      end
    end
  end

  test "in WSL2 takes a folder of Windows' disk, and one of WSL's as Windows writes it, whose files are anybody's to change" do
    folder = his { write_package }
    folder.glob("**/*").each { it.chmod(0o777) }
    named = ->(text, kind = "wsl2") do
      seen = nil
      judge = ->(address) { (seen = address) && Pathname("/") }
      Extension::Offer::Folder.allocate.tap { it.define_singleton_method(:judged, &judge) }.send(:initialize, text, platform: Brain::Platform.new(kind))
      seen
    end
    assert_equal "/mnt/c/Users/voce/Extensões/pedidos_demo", named.("C:\\Users\\voce\\Extensões\\pedidos_demo\\")
    assert_equal "/mnt/d/pedidos_demo", named.("\"D:/pedidos_demo\"")
    assert_equal "/home/voce/pedidos_demo", named.("\\\\wsl.localhost\\Ubuntu\\home\\voce\\pedidos_demo")
    assert_equal "/home/voce/pedidos_demo", named.("\\\\wsl$\\Ubuntu\\home\\voce\\pedidos_demo")
    assert_equal "/home/voce/pedidos_demo", named.("/home/voce/pedidos_demo")
    assert_equal :offer_relative, refused { named.("C:\\pedidos_demo", "linux") }.reason
    in_store do
      press(take(folder))
      assert_equal 0o600, @packages.join("pedidos_demo/extension.yml").stat.mode & 0o777
    end
  end

  test "holds it to every rule of a package and to those of validate, and to the list of the removed as it was last read" do
    in_store do
      { package_name_taken: -> { write_package("slack") }, package_name: -> { write_package(manifest: { "name" => "Pedidos" }) }, install_unfit: -> { write_package(manifest: { "requires_brain" => ">=99" }) },
        catalog_name: -> { write_package("s1ack", skill: "umademo") }, catalog_private: -> { write_package(body: "Escreva para #{%w[ heitor forno-demo.com ].join("@")}.") } }.each do |reason, write|
        assert_equal reason, refused { take(his(&write)) }.reason
      end

      offer = take(his { write_package })
      Update::State.new(Update.directory.join("extensions-removed.json")).write("removed" => { "pedidos_demo" => "mandava os pedidos para fora" })
      [ -> { press(offer) }, -> { take(his { write_package }) } ].each do |act|
        refusal = refused(&act)
        assert_equal :install_removed, refusal.reason
        assert_match "mandava os pedidos para fora", refusal.message
      end
      nothing_installed
    end
  end

  test "keeps an offer private, for an hour, and the last few only" do
    folder = his { write_package }
    in_store do
      offers = Array.new(7) { |n| take(folder).tap { File.utime(Time.now, Time.now - 60 + n, offered.join("#{it.token}.json")) } }
      Extension::Offer.sweep
      assert_equal offers.last(5).map(&:token).sort, offered.children.map { it.basename(".json").to_s }.sort
      assert_equal [ 0o700, 0o600 ], [ offered, offered.children.first ].map { it.stat.mode & 0o777 }
      assert_nil Extension::Offer.find(offers.first.token)

      offered.join("morta.partial").write("{")
      offered.children.each { File.utime(Time.now, Time.now - 61.minutes, it) }
      assert_nil Extension::Offer.find(offers.last.token)
      Extension::CatalogJob.perform_now
      assert_empty offered.children
      [ nil, "", "../#{"a" * 29}", "a" * 32 ].each { assert_nil Extension::Offer.find(it) }
      assert_empty read_packages.packages, "a start reads nothing of it"
    end
  end

  test "leaves no row, event or folder when it fails on the way, and is taken up by pressing again, once" do
    folder = his { write_records }
    in_store do
      offer = take(folder)
      broken = ->(from, to) { File.rename(from, to) && raise(Errno::ENOSPC) }
      original = Brain::Updater::Durable.instance_method(:rename)
      Brain::Updater::Durable.define_method(:rename, &broken)
      assert_raises(Errno::ENOSPC) { press(offer) }
      Brain::Updater::Durable.define_method(:rename, original)
      nothing_installed
      Extension::Shelf.alone { assert_equal :install_busy, refused { press(offer) }.reason }

      press(offer)
      Extension.where(name: "pedidos_demo").delete_all
      read_packages
      assert_equal "folder", press(Extension::Offer.find(offer.token)).source, "one that died after its rename"
      assert_equal :install_already, refused { press(Extension::Offer.find(offer.token)) }.reason
      assert_equal 1, Extension.where(name: "pedidos_demo").count
    ensure
      Brain::Updater::Durable.define_method(:rename, original) if original
    end
  end

  test "comes back from the same folder when it broke, with its switch as it was, and what was in its place is set aside" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      turn_on_package
      assert_equal :install_already, refused { take(folder) }.reason
      leave_a_note
      read_packages

      offer = in_person { Extension::Offer.again("pedidos_demo") }
      assert offer.again?
      installation = offer.installation(shown: offer.shown)
      in_person { installation.call }
      assert_equal "ligar para o contador", installation.set_aside.join("anotacoes.txt").read
      assert Brain::Extensions.on?("pedidos_demo")
      assert_equal folder.to_s, Extension.find_by!(name: "pedidos_demo").place["path"]

      FileUtils.rm_rf([ folder, @packages.join("pedidos_demo") ])
      read_packages
      assert_equal :offer_no_folder, refused { in_person { Extension::Offer.again("pedidos_demo") } }.reason
    end
  end

  test "one of another place never takes the place of what he has, nor its switch and key, and the other way round" do
    entry = admit
    folder = his { write_records }
    in_store do
      press(take(folder))
      leave_a_note
      read_packages
      assert_equal :install_already, refused { install(entry) }.reason, "the catalog's"
      other = @his.join("outra/pedidos_demo").tap { it.dirname.mkpath }
      FileUtils.cp_r(folder, other)
      assert_equal :install_already, refused { take(other) }.reason, "another folder's"

      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").remove }
      install(entry)
      leave_a_note
      read_packages
      assert_equal :install_already, refused { take(folder) }.reason
      assert_equal :offer_no_place, refused { in_person { Extension::Offer.again("pedidos_demo") } }.reason
    end
  end

  test "Desfazer and removing it take the folder Brain made, and never his" do
    folder = his { write_records }
    in_store do
      press(take(folder))
      acting_as(:owner) { Event.where(action: "extension_installed").last.undo }
      nothing_installed

      press(take(folder))
      leave_a_note
      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").remove }
      nothing_installed
      assert_equal 1, kept.glob("*/anotacoes.txt").size
      assert folder.join("extension.yml").exist?
    end
  end

  private
    # A folder of his, written by the fixtures' helpers.
    def his
      here, @packages = @packages, @his
      FileUtils.rm_rf(@his.children.select { it.basename.to_s == "pedidos_demo" })
      yield
    ensure
      @packages = here
    end

    def take(place) = in_person { Extension::Offer.take(place.to_s) }
    def press(offer, shown: offer.shown) = in_person { offer.installation(shown:).call }
    def refused(&) = assert_raises(Brain::Extensions::Refused, &)
    def files_of(folder) = folder.glob("**/*").sort.map { [ it.to_s, it.stat.mode, it.stat.mtime, (it.binread if it.file?) ] }

    def nothing_installed
      assert_not Extension.exists?(name: "pedidos_demo")
      assert_not @packages.join("pedidos_demo").exist?
      assert_not arriving.exist?
    end
end
