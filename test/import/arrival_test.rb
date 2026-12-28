require "test_helper"
require_relative "import_test_helper"

# What brain2_import answers the Core with when the owner imports from the app (P9-01a, spec/09 §1, §3): what is in the folder, in
# counts, and the import bound to it. The folder is his: it is read and never touched.
class Brain2Import::ArrivalTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  test "says what is there in counts, with the version, what comes on and what stays out" do
    found = look(bakery)

    assert_equal({ "name" => "padaria", "version" => "2.63.4", "newer" => false, "events" => 9, "goals" => 1, "projects" => 1,
      "files" => 4, "sources" => 1, "left_out" => { "secrets" => %w[ config/.env ], "hidden" => %w[ RAW/2026/11/meetings/.DS_Store ], "symlink" => %w[ RAW/2026/11/meetings/atalho.md ] },
      "set_aside" => { "history_message" => { "count" => 1, "names" => %w[ MSG-0001 ] } }, "source_kinds" => [ [ "slack-socios", "slack", true, { "channel" => "#socios-demo", "note" => "canal dos sócios" } ] ], "backup" => {}, "routine" => {}, "opportunity_folder" => nil, "extensions" => %w[ processes ] }, found.except("fingerprint", "bytes").merge("left_out" => found["left_out"].transform_values { it["names"] }))
    assert_operator found["bytes"], :>, 0
  end

  test "leaves the folder as it was: names, contents, times and modes, after a look, an import and a refused one" do
    folder = bakery
    before = picture_of(folder)

    found = look(folder)
    bring(folder, found["fingerprint"])
    assert_raises(Brain::Extensions::Refused) { bring(folder, found["fingerprint"]) }

    assert_equal before, picture_of(folder)
    assert_operator Original.count, :>, 0
  end

  test "never opens the file of the keys, nor says what is in it" do
    folder = bakery
    folder.join("config/.env").chmod(0o000)

    found = look(folder)
    result = bring(folder, found["fingerprint"])

    assert_no_match(/segredo-demo|CHAVE_DEMO/, [ found, result ].to_json)
    assert_not Event.where("particulars LIKE '%segredo-demo%'").exists?
  end

  test "takes an older version and one that does not say, and tells a newer one with what it does not know" do
    { "2.10.0" => [ "2.10.0", false ], "2.64.0" => [ "2.64.0", true ], "3.0" => [ "3.0", true ], nil => [ nil, false ] }.each do |version, expected|
      folder = instance([ owner_added, event(2, "oven.lit", data: {}) ]) do |root|
        root.join("brainlib").mkpath
        root.join("brainlib/__init__.py").write(version ? "__version__ = '#{version}'\n" : "raise SystemExit\n")
      end

      found = look(folder)
      assert_equal expected, found.values_at("version", "newer")
      assert_equal 1, found["set_aside"]["event_type_unknown"]["count"]
    end
  end

  test "refuses what is no Brain 2, or one with nothing in it" do
    empty = instance([])
    file = Pathname(@instances).join("arquivo").tap { it.write("x") }

    { @instances => :import_folder_missing, file => :import_folder_missing, "#{@instances}/nada" => :import_folder_missing, empty => :import_nothing_there }.each do |folder, reason|
      assert_equal reason, assert_raises(Brain::Extensions::Refused) { look(folder) }.reason
    end
  end

  test "names the line of the history that does not read" do
    error = assert_raises(Brain::Extensions::Refused) { look(instance([ owner_added, "{\"seq\": 2," ])) }

    assert_equal [ :import_line_unreadable, true ], [ error.reason, error.message.include?("linha 2") ]
  end

  test "refuses a part that is a link leading outside the folder, or nowhere, and follows one that stays inside" do
    outside = Pathname(@instances).join("fora").tap(&:mkpath)
    { "vault/PROCESSED/_ledger/events.jsonl" => "o histórico", "vault/PLANNING/goals.md" => "o plano", "config/brain.toml" => "a configuração", "vault/PROCESSED" => "o histórico" }.each do |part, words|
      folder = instance([ owner_added ])
      moved = outside.join(SecureRandom.hex(4))
      folder.join(part).rename(moved)
      folder.join(part).make_symlink(moved)

      error = assert_raises(Brain::Extensions::Refused, part) { look(folder) }
      assert_equal :import_link_outside, error.reason
      assert_includes error.message, words
      assert_not_includes error.message, outside.to_s
    end

    nowhere = instance([ owner_added ]) { it.join("config/watch.toml").make_symlink("/nao/existe") }
    assert_equal :import_link_outside, assert_raises(Brain::Extensions::Refused) { look(nowhere) }.reason

    inside = instance([ owner_added ]) do |root|
      root.join("vault/PLANNING/goals.md").rename(root.join("plano.md"))
      root.join("vault/PLANNING/goals.md").make_symlink(root.join("plano.md"))
    end
    assert_equal 1, look(inside)["goals"]
  end

  test "follows a folder that is itself a link, since he typed it" do
    linked = Pathname(@instances).join("atalho").tap { it.make_symlink(bakery) }

    assert_equal 9, look(linked)["events"]
  end

  test "refuses a part it may not read, and lists a file or a folder of the documents it may not" do
    skip "root reads a closed file" if Process.uid.zero?
    closed = instance([ owner_added ]) { it.join("vault/PLANNING/goals.md").chmod(0o000) }
    error = assert_raises(Brain::Extensions::Refused) { look(closed) }
    assert_equal [ :import_part_unreadable, true ], [ error.reason, error.message.include?("o plano") ]

    folder = bakery
    raw = folder.join("vault/RAW/2026/11")
    raw.join("fechada").mkpath
    [ raw.join("fechada"), raw.join("meetings/lista-de-insumos.md") ].each { it.chmod(0o000) }
    assert_equal 2, look(folder)["left_out"]["unreadable"]["count"]
    assert_equal [ "RAW/2026/11/fechada", "RAW/2026/11/meetings/lista-de-insumos.md" ],
      Brain2Import::Folder.new(folder).entries.select { it.left_out == "unreadable" }.map(&:path)
  ensure
    raw&.join("fechada")&.chmod(0o700)
  end

  test "lists what is no document, and a folder the system hides once" do
    folder = instance([ owner_added ]) do |root|
      raw = root.join("vault/RAW/2026/11/documents").tap(&:mkpath)
      File.mkfifo(raw.join("cano"))
      raw.join(".git").mkpath
      raw.join(".git/config").write("x")
      root.join("vault/PROFILE").mkpath
      root.join("vault/PROFILE/fora.md").make_symlink("/etc/hosts")
    end

    assert_equal({ "not_a_file" => 1, "hidden" => 1, "symlink" => 1 }, look(folder)["left_out"].transform_values { it["count"] })
  end

  # A Mac's disk may keep "pão" in two characters where the ledger has one, or the other way round.
  test "ties a document to what the agent wrote of it in either Unicode form" do
    %i[ nfd nfc ].each do |on_disk|
      in_ledger = (%i[ nfd nfc ] - [ on_disk ]).first
      name = ->(form) { "RAW/2026/11/meetings/receita-do-pão.md".unicode_normalize(form) }
      lines = [ owner_added, event(2, "artifact.added", id: "PROCESSED/2026/11/receita.md", by: "agent", source: name.(in_ledger), data: { "title" => "Receita", "kind" => "reuniao", "raw" => name.(in_ledger) }),
        event(3, "action.opened", id: "TASK-0001", source: name.(in_ledger), data: { "title" => "Assar", "owner" => "voce" }) ]
      folder = instance(lines) { |root| root.join("vault", name.(on_disk)).tap { it.dirname.mkpath }.write("# #{on_disk}\n") }

      Event.transaction do
        result = bring(folder, look(folder)["fingerprint"])
        assert_empty result.dig(:core, "missing")
        assert_equal [ "processed", Original.sole.code ], [ Original.sole.status, Task.sole.source ]
        raise ActiveRecord::Rollback
      end
    end
  end

  test "counts a file that is the same as another apart, so what was found is all told" do
    folder = bakery
    result = bring(folder, look(folder)["fingerprint"])

    assert_equal [ "RAW/2026/11/meetings/copia-da-ata.md" ], result.dig(:core, "repeated")
    assert_equal 7, result[:files]
    assert_equal result[:files], Original.count + result.dig(:core, "repeated").size + result[:skipped_files].size
    assert_equal({ "tasks" => [ 2, 2 ], "people" => [ 2, 2 ], "goals" => [ 1, 1 ], "artifacts" => [ 1, 1 ] }, result[:compared]["records"].slice("tasks", "people", "goals", "artifacts"))
    assert_equal({ "mine" => [ 1, 1 ], "waiting" => [ 1, 1 ], "proposals" => [ 0, 0 ], "questions" => [ 0, 0 ] }, result[:compared]["open"])
  end

  test "imports nothing from a folder that is not as he saw it, before or while it is read" do
    changes = { "a line more" => ->(root) { root.join("vault/PROCESSED/_ledger/events.jsonl").open("a") { it.write("\n") } },
      "a file less" => ->(root) { root.join("vault/RAW/2026/11/meetings/lista-de-insumos.md").delete },
      "a file more" => ->(root) { root.join("vault/RAW/nova.md").write("x") },
      "another file of the same size and time" => lambda { |root|
        path = root.join("vault/RAW/2026/11/meetings/lista-de-insumos.md")
        time, other = path.mtime, path.dirname.join("outra")
        other.write("# Lista de insumoS\n")
        File.utime(time, time, other)
        other.rename(path)
      },
      "the folder gone" => ->(root) { root.rename("#{root}-foi") } }

    changes.each do |what, change|
      folder = bakery(SecureRandom.hex(4))
      seen = look(folder)["fingerprint"]
      change.call(folder)
      just_before(Brain::Extensions::CoreImport, :finish) { flunk "#{what}: it was imported before it was compared" }
      assert_includes %i[ import_folder_changed import_folder_missing ], assert_raises(Brain::Extensions::Refused, what) { bring(folder, seen) }.reason, what

      folder = bakery(SecureRandom.hex(4))
      error = assert_raises(Brain::Extensions::Refused, "#{what}, meanwhile") { bring(folder, look(folder)["fingerprint"], meanwhile: -> { change.call(folder) }) }
      assert_includes %i[ import_folder_changed import_folder_missing ], error.reason
      assert_equal [ 0, 0, 0 ], [ Person.count, Event.count, ActiveStorage::Blob.count ], what
    end
  end

  test "asks nothing again for a hidden file that only opening the folder makes" do
    folder = bakery
    seen = look(folder)["fingerprint"]
    folder.join("vault/RAW/2026/.DS_Store").write("x")

    assert_equal 9, bring(folder, seen)[:events].values.sum
  end

  private
    def bakery(name = "padaria") = write_bakery(File.join(@instances, name))

    def bring(folder, fingerprint, meanwhile: nil)
      given = nil
      just_before(Brain::Extensions::CoreImport, :finish) { meanwhile.call } if meanwhile
      acting_as(:owner) { Brain2Import::Arrival.bring(folder.to_s, fingerprint:) { given = it } }
      given
    end
end
