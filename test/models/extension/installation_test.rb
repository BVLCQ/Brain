require "test_helper"
require "support/store_fixtures"

# Installing from the catalog (P7-06, N-04, R2, ADR-0030 items 46 and 47).
class Extension::InstallationTest < ActiveSupport::TestCase
  include StoreFixtures, DiskFixtures

  test "installs the pinned commit, off, with its version, commit and digest, and loads it at once" do
    entry = admit
    in_store do
      extension = install(entry)

      assert_equal [ "declarative", "catalog", "1.0.0", entry["sha"], entry["digest"], false ], extension.reload.then { [ it.kind, it.source, it.version, it.pinned_commit, it.content_digest, it.enabled ] }
      event = extension.events.sole
      assert_equal [ "extension_installed", "owner", { "extension" => "pedidos_demo", "version" => "1.0.0", "commit" => entry["sha"], "digest" => entry["digest"], "from" => "catalog" } ], [ event.action, event.presence, event.particulars ]
      assert_equal entry["digest"], Brain::Extensions.registry.packages.fetch("pedidos_demo").digest
      assert_equal [ 0o700, 0o600 ], [ @packages.join("pedidos_demo"), @packages.join("pedidos_demo/extension.yml") ].map { it.stat.mode & 0o777 }
      assert_not arriving.exist?

      turn_on_package
      acting_as(:owner) { assert_equal "PED-0001", add_order.code }
      assert_equal [ "pedidos_demo" ], read_packages.packages.keys, "a start reads the same, held to its pin"
    end
  end

  test "asks GitHub for the list, the index and the commit, and says nothing of him" do
    entry = admit
    in_store do
      install(entry)
      assert_equal [ [ "extensions.catalog", "raw.githubusercontent.com", "none", 0 ] ] * 2 + [ [ "extensions.package", "github.com", "none", EgressEntry.last.bytes_out ] ],
        EgressEntry.order(:id).pluck(:purpose, :host, :payload_class, :bytes_out)
    end
  end

  test "is his in person: no agent, with his words or not, no run and no schedule installs one" do
    entry = admit
    in_store do
      %i[ agent relay unattended system ].each do |who|
        assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { install(entry, who:) }
        acting_as(who) do
          assert_equal :purpose_off, assert_raises(Outbound::Refused) { Outbound.request("extensions.package", "#{REPO}.git/git-upload-pack", method: :post, payload_class: "none") }.reason
        end
      end
      nothing_installed
      assert_not_requested :any, /github/
    end
  end

  test "refuses what is not what his dialog showed: another commit, digest or place in the catalog now" do
    entry = admit
    in_store do
      { "sha" => "b" * 40, "digest" => "sha256:#{"c" * 64}", "subdir" => "outra", "repo" => "https://github.com/outra-demo/pedidos" }.each do |field, other|
        catalog_answers entries: [ entry.merge(field => other) ]
        assert_equal :install_moved, refused(entry).reason, field
      end
      catalog_answers entries: []
      assert_equal :install_unlisted, refused(entry).reason
      assert_not_requested :post, /github/
      nothing_installed
    end
  end

  test "refuses files that are not those the catalog admitted, whatever the commit says" do
    entry = admit
    in_store do
      lying = entry.merge("digest" => "sha256:#{"d" * 64}")
      catalog_answers entries: [ lying ]
      assert_equal :install_digest, refused(lying).reason
      other = entry.merge("sha" => commit_package(away { write_records(manifest: { "version" => "6.6.6" }) }))
      catalog_answers entries: [ other ]
      assert_equal :install_digest, refused(other).reason
      broken = entry.merge("sha" => commit_package(away { write_package(files: { "extension.yml" => "nome: [" }) }))
      catalog_answers entries: [ broken ]
      assert_equal :install_digest, refused(broken).reason, "told before anything is written or read as a package"
      nothing_installed
    end
  end

  test "refuses a package that asks for more, or says other of itself, than the catalog told him, and an entry that says other than he was shown" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks transcripts ], routines: []) }
    in_store do
      { "title" => "Outra", "summary" => "Só olha.", "version" => "2.0.0", "category" => "reports", "requires_brain" => ">=2" }.each do |field, told|
        catalog_answers entries: [ other = entry.merge(field => told) ]
        assert_equal [ :install_moved, :install_differs ], [ entry, other ].map { refused(it).reason }, field
      end
      { "reads" => %w[ tasks ], "hosts" => [ entry.dig("asks", "hosts").first ], "credential" => [], "skills" => %w[ outra ], "requires" => %w[ slack ], "routines" => %w[ conferir ] }.each do |kind, told|
        catalog_answers entries: [ other = entry.merge("asks" => entry["asks"].merge(kind => told)) ]
        assert_equal [ :install_moved, :install_differs ], [ entry, other ].map { refused(it).reason }, kind
      end
      catalog_answers entries: [ other = entry.merge("asks" => entry["asks"].except("reads")) ]
      assert_equal [ :install_moved, :install_differs ], [ entry, other ].map { refused(it).reason }
      nothing_installed
      catalog_answers entries: [ entry.merge("asks" => entry["asks"].transform_values(&:reverse)) ]
      install(entry)
    end
  end

  test "installs nothing the catalog removed, nor anything while its list cannot be read now" do
    entry = admit
    in_store do
      catalog_answers removed: { "pedidos_demo" => "mandava os pedidos para outro lugar" }
      refusal = refused(entry)
      assert_equal :install_removed, refusal.reason
      assert_match "mandava os pedidos para outro lugar", refusal.message
      assert_empty Extension::Catalog.entries, "nor shows it"

      catalog_answers
      { LIST => "offline", INDEX => "index" }.each do |file, _|
        stub_request(:get, file).to_timeout
        assert_equal :install_unread, refused(entry).reason, file
        catalog_answers
      end
      nothing_installed
      install(entry)
    end
  end

  test "refuses a name that is Brain's, an official's or taken, and one in other letters on this disk" do
    in_store do
      { "slack" => :package_name_taken, "task" => :package_name_taken, "tarefas" => :package_name_taken }.each do |name, reason|
        assert_equal reason, refused(admit(name) { write_package(name, skill: "daquidemo") }).reason, name
      end

      entry = admit
      @packages.join("Pedidos_Demo").mkpath
      if @packages.join("pedidos_demo").exist?
        assert_equal :install_folder_taken, refused(entry).reason
        assert_equal [ "Pedidos_Demo" ], @packages.children.map { it.basename.to_s }
      end
      FileUtils.rm_rf(@packages.join("Pedidos_Demo"))
      File.symlink("/nada", @packages.join("pedidos_demo"))
      assert_equal :install_folder_taken, refused(entry).reason
      File.unlink(@packages.join("pedidos_demo"))

      install(entry)
      assert_equal :install_already, refused(entry).reason
    end
  end

  test "refuses what would not hold together with the rest: a missing need, a newer Brain, a skill, a code or a step that is taken" do
    in_store do
      install(admit { write_records(skill: "pedidosdemo") })
      cases = {
        "a need" => [ :install_unfit, -> { write_package("outra_demo", manifest: { "requires" => { "falta_demo" => ">=1.0" } }) } ],
        "a newer Brain" => [ :install_unfit, -> { write_package("outra_demo", manifest: { "requires_brain" => ">=99" }) } ],
        "a skill" => [ :package_skill_taken, -> { write_package("outra_demo", skill: "pedidosdemo") } ],
        "a type of record" => [ :package_record_taken, -> { write_records("outra_demo") } ]
      }
      cases.each do |what, (reason, write)|
        assert_equal reason, refused(admit("outra_demo", repo: "https://github.com/padaria-demo/outra", &write)).reason, what
        assert_not @packages.join("outra_demo").exist?
      end
      assert_not Extension.exists?(name: "outra_demo")
    end
  end

  test "leaves no row, event or folder when it fails on the way" do
    entry = admit
    in_store do
      full = ->(*, **) { raise Errno::ENOSPC }
      placed = ->(from, to) { File.rename(from, to) && raise(Errno::ENOSPC) }
      { "the disk" => [ Brain::Updater::Durable, :rename, full ], "the disk, once it is in its place" => [ Brain::Updater::Durable, :rename, placed ],
        "the event" => [ Extension, :track_event, full ] }.each do |what, (owner, method, broken)|
        original = owner.instance_method(method)
        owner.define_method(method, &broken)
        assert_raises(Errno::ENOSPC, what) { install(entry) }
        nothing_installed
      ensure
        owner.define_method(method, original)
      end

      install(entry)
    end
  end

  test "goes on from an install that died: a folder beside is swept, and one in its place with no row is taken as it is" do
    entry = admit
    in_store do
      arriving.join("abc/pedidos_demo").mkpath
      install(entry)
      assert_not arriving.exist?

      Extension.where(name: "pedidos_demo").delete_all
      read_packages
      catalog_answers entries: [ lying = entry.merge("asks" => entry["asks"].merge("reads" => %w[ people ])) ]
      assert_equal :install_differs, refused(lying).reason, "held to what he was shown, as any other"
      catalog_answers
      extension = install(entry)
      assert_equal [ "catalog", entry["digest"], false ], extension.reload.then { [ it.source, it.content_digest, it.enabled ] }
      assert_requested :post, "#{REPO}.git/git-upload-pack", times: 1

      Extension.where(name: "pedidos_demo").delete_all
      @packages.join("pedidos_demo/extension.yml").write("name: outra\n", mode: "a")
      assert_equal :install_folder_taken, refused(entry).reason, "changed since it was loaded"
    end
  end

  test "installs again one whose folder went away, before and after a start has seen it, with its switch as it was" do
    entry = admit
    in_store do
      install(entry)
      turn_on_package
      [ -> { }, -> { read_packages } ].each do |start|
        FileUtils.rm_rf(@packages.join("pedidos_demo"))
        start.call
        install(entry)
        assert_equal [ 1, true ], [ Extension.where(name: "pedidos_demo").count, Extension.find_by!(name: "pedidos_demo").enabled ]
        assert_equal entry["digest"], Extension::Shelf.digest_of("pedidos_demo")
        assert Brain::Extensions.on?("pedidos_demo")
        assert_equal :install_already, refused(entry).reason
      end
      assert_equal %w[ extension_installed extension_enabled extension_reinstalled extension_reinstalled ], Event.where(eventable_type: "Extension").order(:id).pluck(:action)
      assert_not kept.exist?
      event = Event.where(action: "extension_reinstalled").last
      assert_raises(Event::Undoable::Refused, "it would take away what he had set") { acting_as(:owner) { event.undo } }
    end
  end

  test "installs again one whose folder was changed, sets that folder aside whole, and puts it back when it fails" do
    entry = admit
    in_store do
      install(entry)
      turn_on_package
      leave_a_note
      read_packages
      assert Brain::Extensions.registry.broken.key?("pedidos_demo")

      placed = ->(from, to) { File.rename(from, to) && (raise(Errno::ENOSPC) unless to.to_s.include?("-set-aside")) }
      { rename: placed, tree: ->(*) { raise Errno::ENOSPC } }.each do |method, broken|
        original = Brain::Updater::Durable.instance_method(method)
        Brain::Updater::Durable.define_method(method, &broken)
        assert_raises(Errno::ENOSPC) { install(entry) }
        assert_equal [ true, [], 0 ], [ @packages.join("pedidos_demo/anotacoes.txt").exist?, kept.children, Event.where(action: "extension_reinstalled").count ], method
      ensure
        Brain::Updater::Durable.define_method(method, original)
      end

      installation = Extension::Installation.new("pedidos_demo", shown: shown(entry))
      acting_as(:owner) { installation.call }
      assert installation.again?
      assert_equal [ installation.set_aside ], kept.children
      assert_equal "ligar para o contador", installation.set_aside.join("anotacoes.txt").read
      assert_equal entry["digest"], Extension::Shelf.digest_of("pedidos_demo")
      assert Brain::Extensions.on?("pedidos_demo")
      assert_equal %w[ pedidos_demo ], read_packages.packages.keys, "a start reads nothing of what is set aside"
      assert_empty Brain::Extensions.registry.broken
    end
  end

  test "one installed again from a newer entry reads and reaches nothing more than he had said yes to" do
    entry = admit { write_connected("pedidos_demo", reads: %w[ tasks ]) }
    in_store do
      install(entry)
      acting_as(:owner) { Extension.turn_on("pedidos_demo", reads: %w[ pedidos_demo@tasks ]) }
      extension = Extension.find_by!(name: "pedidos_demo")
      in_person { extension.allow_network }
      assert extension.network_allowed?
      leave_a_note
      read_packages
      install(admit { write_connected("pedidos_demo", hosts: %w[ outra.forno-demo.example ], reads: %w[ tasks transcripts ]) })
      extension = Extension.find_by!(name: "pedidos_demo")
      assert_equal [ true, %w[ transcripts ], false ], [ extension.enabled, extension.reads_to_accept, extension.network_allowed? ]
    end
  end

  test "takes the place of nothing the catalog did not install, nor of one that is loaded and has another version there" do
    entry = admit
    in_store do
      install(entry)
      leave_a_note
      catalog_answers entries: [ newer = entry.merge("sha" => "b" * 40, "digest" => "sha256:#{"c" * 64}") ]
      assert_equal :install_already, refused(newer).reason, "an update, which is asked apart"
      catalog_answers
      assert @packages.join("pedidos_demo/anotacoes.txt").exist?
      @packages.join("pedidos_demo/anotacoes.txt").delete
      Extension.find_by!(name: "pedidos_demo").update_columns(source: "local", content_digest: nil)
      assert_equal :install_already, refused(entry).reason, "one of his own, by the same name"
    end
  end

  test "is one at a time" do
    entry = admit
    in_store do
      Extension::Shelf.alone { assert_equal :install_busy, refused(entry).reason }
      nothing_installed
    end
  end

  test "Desfazer takes the row and the folder away; removing it keeps the records, and it is installed again" do
    entry = admit
    in_store do
      install(entry)
      turn_on_package
      acting_as(:owner) { Event.where(action: %w[ extension_installed extension_enabled ]).order(id: :desc).first(2).each(&:undo) }
      nothing_installed

      install(entry)
      turn_on_package
      acting_as(:owner) { add_order }
      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").remove }
      nothing_installed
      assert_equal [ 1, 2 ], [ ExtensionRecord.count, Event.where(action: "extension_removed").count ]
      assert_not Brain::Extensions.registry.packages.key?("pedidos_demo")
      install(entry)
      turn_on_package
      acting_as(:owner) { assert_equal "PED-0002", add_order.code }
    end
  end

  test "Desfazer deletes the folder it put there, loaded or not, and sets aside one that has something of his" do
    entry = admit
    in_store do
      undo = -> { acting_as(:owner) { Event.where(action: "extension_installed").order(:id).last.undo } }
      install(entry)
      Brain::Extensions.registry.forget("pedidos_demo")
      undo.call
      nothing_installed
      assert_not kept.exist? && kept.children.any?

      [ -> { }, -> { read_packages } ].each_with_index do |start, before|
        install(entry)
        leave_a_note
        start.call
        event = undo.call
        nothing_installed
        assert_not Brain::Extensions.registry.broken.key?("pedidos_demo")
        assert_equal before + 1, kept.glob("*/anotacoes.txt").size
        assert_equal 1, Extension::Shelf.asides_of(Array(event)).size
      end
      assert_empty read_packages.packages
      assert_equal 0o700, kept.stat.mode & 0o777
    end
  end

  test "leaves in its place the folder of one he put there himself" do
    in_store do
      write_package
      read_packages
      turn_on_package
      acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").remove }
      assert @packages.join("pedidos_demo/extension.yml").exist?
    end
  end

  test "a removal that is rolled back takes no folder" do
    entry = admit
    in_store do
      install(entry)
      Extension.transaction do
        acting_as(:owner) { Extension.find_by!(name: "pedidos_demo").remove }
        raise ActiveRecord::Rollback
      end
      assert Extension.exists?(name: "pedidos_demo")
      assert @packages.join("pedidos_demo/extension.yml").exist?
    end
  end

  test "the process of the jobs starts again once for an extension it has not read, and never while something is at work" do
    entry = admit
    in_store do
      install(entry)
      assert_equal 0, restarts { Extension::Shelf.catch_up }
      Brain::Extensions.registry.forget("pedidos_demo")

      Run::Lock.hold(runs(:between_steps_demo)) { assert_equal 0, restarts { Extension::Shelf.catch_up } }
      Update.job.start({ "version" => "3.0.1" })
      assert_equal 0, restarts { Extension::Shelf.catch_up }, "an update stops and starts Brain itself"
      Update.job.finish(:failed)
      assert_equal 1, restarts { 3.times { Extension::Shelf.catch_up } }
      read_packages
      assert_equal 0, restarts { Extension::Shelf.catch_up }

      Brain::Extensions.registry.forget("pedidos_demo")
      assert_equal 1, restarts { 3.times { Extension::Shelf.catch_up } }, "it was there, so it may be asked for again"
    end
  end

  test "the process of the jobs starts again for one it left out, once its folder is right again, and not before" do
    entry = admit
    in_store do
      install(entry)
      leave_a_note
      read_packages
      assert_equal 0, restarts { Extension::Shelf.catch_up }
      left = Brain::Extensions.registry.broken.fetch("pedidos_demo")
      install(entry)
      Brain::Extensions.registry.forget("pedidos_demo")
      Brain::Extensions.registry.leave_out(left)
      assert_equal 1, restarts { 3.times { Extension::Shelf.catch_up } }
    end
  end

  private
    def refused(entry, **) = assert_raises(Brain::Extensions::Refused) { install(entry, **) }

    def nothing_installed
      assert_not Extension.exists?(name: "pedidos_demo")
      assert_not @packages.join("pedidos_demo").exist?
      assert_not arriving.exist?
      assert_not Brain::Extensions.registry.packages.key?("pedidos_demo")
    end

    def restarts
      count, before = 0, Brain::NativeExtensions.instance_variable_get(:@restarter)
      Brain::NativeExtensions.instance_variable_set(:@restarter, -> { count += 1 })
      yield
      count
    ensure
      Brain::NativeExtensions.instance_variable_set(:@restarter, before)
    end
end
