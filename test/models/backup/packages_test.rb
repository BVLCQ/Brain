require "test_helper"
require "support/package_fixtures"

# The packages of the declarative extensions in a copy (issue #372, ADR-0025 item 1): the owner's texts, read as a start of Brain
# reads them, named by the list and proved by the check.
class Backup::PackagesTest < ActiveSupport::TestCase
  include BackupWorkspace, PackageFixtures

  setup do
    source
    add_file("um")
    Brain::Extensions::Declarative.root = @packages
  end

  # The page keeps what it read of a copy's list, and the version before this one had read "broken" of a list with packages.
  test "reads again a copy that the version before packages kept as one it cannot read" do
    write_package
    copy, store, kept = make_copy, ActiveSupport::Cache::MemoryStore.new, Rails.cache
    Rails.cache = store
    stat = copy.path.join("manifest.json").lstat
    store.write([ "backup-copy", copy.path.to_s, stat.mtime.to_f, stat.size, stat.ino ], { "state" => "broken" })
    assert_predicate Backup::Copy.new(copy.path), :ok?
    assert_equal [ copy.name ], shelf.own.map(&:name)

    store.write([ "backup-copy", Backup::Copy::WITH_PACKAGES, copy.path.to_s, stat.mtime.to_f, stat.size, stat.ino ], { "state" => "broken" })
    assert_not Backup::Copy.new(copy.path).ok?, "what this version read is kept"
  ensure
    Rails.cache = kept
  end

  test "keeps the newest old copy with the package of an extension Brain still has, while the last copy is without it" do
    %w[ pedidos_demo agenda_demo ].each { Extension.create!(name: it, kind: "declarative", version: "1.0.0", enabled: false) }
    write_package
    write_package("agenda_demo")
    older, newest = make_copy(at: 30.days.ago), make_copy(at: 29.days.ago)
    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    5.times { |day| make_copy(at: (20 - day).days.ago) }

    pruned = prune
    assert_equal [ [ newest.name, [], [], [ "pedidos_demo" ], true ] ], pruned.spared.map { [ it.copy.name, it.documents, it.versions, it.packages, it.read ] }
    assert_not older.path.exist?, "the newest is enough"

    write_package
    assert_empty prune.spared, "it is in the last copy again"
    assert_not newest.path.exist?
  end

  test "lets the copy go once the extension is out of Brain, and when a copy that stays has the package" do
    row = Extension.create!(name: "pedidos_demo", kind: "declarative", version: "1.0.0", enabled: false)
    write_package
    old, within = make_copy(at: 30.days.ago), make_copy(at: 4.days.ago)
    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    3.times { |day| make_copy(at: (3 - day).days.ago) }
    assert_empty prune(keep: 5).spared
    assert_not old.path.exist?

    assert_equal [ within.name ], prune(keep: 1).spared.map { it.copy.name }
    row.destroy!
    assert_empty prune(keep: 1).spared
    assert_not within.path.exist?
  end

  test "keeps no more than three copies for packages, the newest, and names what the number leaves out before it goes" do
    copies = %w[ um_demo dois_demo tres_demo quatro_demo ].map.with_index { |name, index| copy_of_package(name, at: (30 - index).days.ago) }

    pruned = prune(keep: 1)
    assert_equal copies.reverse.map(&:name), pruned.spared.map { it.copy.name }
    assert_equal [ [], [], [], [ "um_demo" ] ], pruned.spared.map(&:last_call)
    assert_equal [ [ "quatro_demo" ], [ "tres_demo" ], [ "dois_demo" ], [] ], pruned.spared.map(&:packages)
    assert_empty pruned.lost
    assert_predicate copies.first.path, :exist?, "said first"

    pruned = prune(keep: 1, warned: [ "um_demo" ])
    assert_equal [ "um_demo" ], pruned.lost
    assert_equal copies.drop(1).reverse.map(&:name), pruned.spared.map { it.copy.name }
    assert_not copies.first.path.exist?
  end

  test "counts only the copies that read back, so three damaged ones never push out the sound one" do
    sound = copy_of_package("pedidos_demo", at: 40.days.ago)
    damaged = 4.times.map { |day| copy_of_package("pedidos_demo", at: (30 - day).days.ago).tap { |copy| damage(copy, "pedidos_demo") } }

    pruned = prune(keep: 1)
    assert_equal [ *damaged.last(3).reverse.map(&:name), sound.name ], pruned.spared.map { it.copy.name }
    assert_equal [ false, false, false, true ], pruned.spared.map(&:read)
    assert_empty pruned.spared.flat_map(&:last_call) + pruned.lost
    assert_equal 1, pruned.kept, "the damaged have a number too, and no damaged one is ever deleted"
  end

  test "names the only sound copy of a package before it goes, when a damaged one that stays has the package too" do
    sound = copy_of_package("um_demo", at: 40.days.ago)
    older = copy_of_package("um_demo", at: 39.days.ago).tap { damage(it, "um_demo") }
    damaged = 3.times.map { |day| copy_of_package("um_demo", at: (35 - day).days.ago).tap { damage(it, "um_demo") } }
    %w[ dois_demo tres_demo quatro_demo ].each_with_index { |name, index| copy_of_package(name, at: (30 - index).days.ago) }

    pruned = prune(keep: 1)
    assert_equal [ [ sound.name, [ "um_demo" ], true ] ], pruned.spared.select { it.last_call.any? }.map { [ it.copy.name, it.last_call, it.read ] }
    assert_equal damaged.reverse.map(&:name), pruned.spared.select { !it.read }.map { it.copy.name }

    assert_equal [ "um_demo" ], prune(keep: 1, warned: [ "um_demo" ]).lost
    assert_not sound.path.exist?
    assert_empty prune(keep: 1).then { it.spared.flat_map(&:last_call) + it.lost }, "only damaged ones are left, and the newest of them stay"
    assert_predicate older.path, :exist?
  end

  test "says no package gone while the last copy with it could not go" do
    names = %w[ um_demo dois_demo tres_demo quatro_demo ]
    old = names.map.with_index { |name, index| copy_of_package(name, at: (30 - index).days.ago).tap { |copy| damage(copy, name) } }.first
    assert_equal [ [ "um_demo" ], false ], prune(keep: 1).spared.last.then { [ it.last_call, it.read ] }

    pruned = prune(keep: 1, warned: [ "um_demo" ])
    assert_equal [ 1, [] ], [ pruned.kept, pruned.lost ]
    assert_predicate old.path, :exist?
  end

  test "a copy kept for a document counts for no package, and says both" do
    Extension.create!(name: "pedidos_demo", kind: "declarative", version: "1.0.0", enabled: false)
    write_package
    old = make_copy(at: 30.days.ago)
    FileUtils.rm_rf(@packages.join("pedidos_demo"))
    stored_path("um").delete

    spared = prune(keep: 1).spared.sole
    assert_equal [ old.name, 1, [ "pedidos_demo" ] ], [ spared.copy.name, spared.documents.size, spared.packages ]
  end

  test "takes each package whole, on the list with its digests, and the check proves it" do
    write_records("pedidos_demo", skill: "pedidosdemo")
    write_package("agenda_demo")
    @packages.join("agenda_demo/.DS_Store").write("x")
    copy = make_copy

    assert_equal [ 2, %w[ agenda_demo pedidos_demo ], [] ], copy.manifest.values_at("format", "packages", "packages_left")
    sound = picture(@packages).except("agenda_demo/.DS_Store")
    assert_equal %w[ commands.yml extension.yml locales/pt-BR.yml mcp/prompts/pedidosdemo.md records.yml ], sound.keys.grep(/\Apedidos/).map { it.delete_prefix("pedidos_demo/") }.sort
    assert_equal sound, picture(copy.path.join("extensoes"))
    assert_equal sound.transform_keys { "extensoes/#{it}" }, copy.manifest["entries"].select { it["path"].start_with?("extensoes/") }.to_h { it.values_at("path", "sha256") }
    assert_equal [ 0o600, 0o700 ], [ "extensoes/agenda_demo/extension.yml", "extensoes/agenda_demo" ].map { copy.path.join(it).stat.mode & 0o777 }
    assert_equal picture(copy.path).except("manifest.json").keys.sum { copy.path.join(it).size }, copy.bytes
    assert_equal 1, copy.files, "a package's file is no document"
    assert copy.untouched?(every_byte: true)

    file = copy.path.join("extensoes/agenda_demo/extension.yml")
    file.write(file.read.sub("1.0.0", "1.0.1"))
    assert_raises(Backup::Refused) { Backup::Copy.new(copy.path).verify }
  end

  test "takes one that breaks a rule of what may run, which is his text all the same" do
    write_package("agenda_demo", manifest: { "requires_brain" => ">=99", "doors" => [] })
    assert_equal [ [ "agenda_demo" ], [] ], make_copy.manifest.values_at("packages", "packages_left")
  end

  test "leaves out, and names, what is not a package's to read: a link, a stray file, a name that is none" do
    secret = @packages.join("segredo.md").tap { it.write("segredo") }
    write_package("ligado_demo").join("records.yml").make_symlink(secret)
    write_package("solto_demo").join("leia-me.txt").write("x")
    write_package("Agenda”\nDemo", skill: nil)
    @packages.join("atalho_demo").make_symlink(write_package("agenda_demo"))
    @packages.join("nota.txt").write("nenhuma pasta")
    copy = make_copy

    assert_equal [ [ "agenda_demo" ], [ "Agenda Demo", "atalho_demo", "ligado_demo", "solto_demo" ] ], copy.manifest.values_at("packages", "packages_left").map(&:sort)
    assert_equal [ "agenda_demo" ], copy.path.join("extensoes").children(false).map(&:to_s)
    assert_not copy.path.find.select(&:file?).any? { it.binread.include?("segredo") }
  end

  test "reads no folder of packages that is a link" do
    write_package
    Brain::Extensions::Declarative.root = @workspace.join("atalho").tap { it.make_symlink(@packages) }
    assert_equal [ 1, [], [ "atalho" ] ], make_copy.manifest.values_at("format", "packages", "packages_left")
  end

  test "is of the first format with none, which a Brain from before them reads" do
    assert_equal [ 1, [], [] ], make_copy.manifest.values_at("format", "packages", "packages_left")
  end

  test "reads a copy from before them, and says that it does not know of any" do
    copy = make_copy
    copy.path.join("manifest.json").write(JSON.generate(copy.manifest.except("packages", "packages_left")))
    old = Backup::Copy.new(copy.path)
    assert old.verify
    assert_equal [ true, nil, [] ], [ old.ok?, old.packages, old.packages_left ]
  end

  test "believes no list whose packages leave their folder, or are not what it names" do
    write_package
    copy = make_copy
    good = copy.manifest
    entry = good["entries"].find { it["path"] == "extensoes/pedidos_demo/extension.yml" }
    # Each names what it carries, so only the path can tell.
    at = ->(path) { good.merge("packages" => good["packages"] | [ path.split("/")[1] ], "entries" => good["entries"] + [ entry.merge("path" => path) ]) }
    bad = { "out of it" => at["extensoes/pedidos_demo/../../fora"], "out by its name" => at["extensoes/../extension.yml"], "another case" => at["extensoes/Pedidos_demo/extension.yml"],
      "another case of a file" => at["extensoes/pedidos_demo/Records.yml"], "an accent in two pieces" => at["extensoes/pedidos_demo/mcp/prompts/cafe\u0301.md"], "no file of the layout" => at["extensoes/pedidos_demo/run.rb"],
      "a line break" => at["extensoes/pedidos_demo/records.yml\n"], "a folder alone" => at["extensoes/pedidos_demo"], "one it does not name" => at["extensoes/outra_demo/extension.yml"].merge("packages" => good["packages"]),
      "one with no file" => good.merge("packages" => %w[ outra_demo pedidos_demo ]), "of the first format" => good.merge("format" => 1), "of a later one" => good.merge("format" => 3),
      "too large" => good.merge("entries" => good["entries"].map { it == entry ? it.merge("size" => 2.megabytes) : it }), "a document's row" => good.merge("entries" => good["entries"].map { it == entry ? it.merge("id" => 1, "md5" => "x") : it }),
      "names that are none" => good.merge("packages_left" => [ 1 ]) }

    bad.each do |what, list|
      copy.path.join("manifest.json").write(JSON.generate(list))
      assert_nil Backup::Copy.new(copy.path).manifest, what
    end
    copy.path.join("manifest.json").write(JSON.generate(good))
    assert Backup::Copy.new(copy.path).verify
  end

  test "the step says how many went in, and warns of those that did not" do
    write_package
    made = work(token: "cd" * 8)
    steps = Class.new(Backup::Steps) { define_method(:work) { made } }.new(Run.new(arguments: {}))
    assert_equal "Com o pacote de 1 extensão declarativa.", steps.settings
    made.discard
    write_package("solto_demo").join("leia-me.txt").write("x")
    assert_match(/ficou sem o pacote da extensão “solto_demo”/, assert_raises(Run::Warning) { steps.settings }.message)
  end

  test "names the package whose last copy goes at the next backup, and then says that it went" do
    own, new_source = source, Backup::Source.method(:new)
    Backup::Source.define_singleton_method(:new) { |**| own }
    acting_as(:owner) { Preference.current.arrange_backup({ "folder" => folder.to_s, "weekday" => 7, "time" => "03:00", "keep" => 4 }) }
    old = %w[ um_demo dois_demo tres_demo quatro_demo ].map.with_index { |name, index| copy_of_package(name, at: (30 - index).days.ago) }
    4.times { |day| make_copy(at: (10 - day).days.ago) }

    shelved = -> { acting_as(:owner) { Backup.start_now }.tap(&:execute_now).reload.steps.find { it.key == "shelve" } }
    said = shelved.call
    assert_predicate said, :warned?
    assert_match "3 cópias antigas ficaram além do número, por pacotes de extensões declarativas", said.message
    assert_match "A última cópia com o pacote da extensão “um_demo” sai no próximo backup.", said.message
    assert_equal [ "um_demo" ], Backup::Standing.new.spared.fetch(old.first.name).last_call

    said = shelved.call
    assert_predicate said, :warned?
    assert_match "Saiu a última cópia com o pacote da extensão “um_demo”, como o backup anterior avisou.", said.message
    assert_not old.first.path.exist?
    assert_no_match(/um_demo/, shelved.call.message)
  ensure
    Backup::Source.define_singleton_method(:new, new_source)
  end

  private
    def prune(keep: 4, **) = shelf.prune(keep:, latest: make_copy, latest_read: true, **)

    # A copy with the package of an extension Brain has, which is gone from this computer after.
    def copy_of_package(name, at:)
      Extension.find_or_create_by!(name:) { it.assign_attributes(kind: "declarative", version: "1.0.0", enabled: false) }
      write_package(name)
      make_copy(at:).tap { FileUtils.rm_rf(@packages.join(name)) }
    end

    def damage(copy, name) = copy.path.join("extensoes/#{name}/extension.yml").then { it.binwrite("X" * it.size) }
end
