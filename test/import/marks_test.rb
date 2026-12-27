require "test_helper"
require_relative "import_test_helper"

# What he marked on Brain 2's screens and Brain 2 has not taken in (Brain2Import::Marks, harvest.py): lost with the folder, so it is
# counted before his yes and named after it.
class Brain2Import::MarksTest < ActiveSupport::TestCase
  include ImportTestHelper, DiskFixtures

  test "names a box and a status that are not as Brain 2 wrote them, and none that it only had not written again" do
    # The fourth he ticked and the history has it closed already; the sixth was opened again since Brain 2 wrote it ticked.
    folder = marked({ "TASK-0001" => false, "TASK-0002" => false, "TASK-0003" => true, "TASK-0004" => false, "TASK-0006" => true }, { "TASK-0005" => "a fazer", "TASK-0006" => "a fazer", "OPP-0001" => "ideia", "OPP-0002" => "ideia" },
      "todo.md" => "# Hoje\n- [x] TASK-0001 Assar\n- [ ] TASK-0002 Limpar\n- [ ] A-0003 Medir\n- [x] TASK-0004 Pesar\n- [x] TASK-0006 Provar\n- [x] TASK-0099 Sumiu\n- [ ] comprar fermento\n",
      "records/actions/TASK-0005.md" => "---\nstatus: \"Fazendo\"\n---\n", "records/actions/TASK-0006.md" => "---\nstatus: a fazer\n---\n",
      "records/opportunities/OPP-0001.md" => "---\nstatus: triagem\n---\n", "records/opportunities/OPP-0002.md" => "---\nstatus: ideia\n---\n")

    assert_equal({ "count" => 4, "names" => %w[ TASK-0001 TASK-0003 TASK-0005 OPP-0001 ] }, look(folder)["set_aside"]["marks_uncollected"])
    assert_nil look(folder)["set_aside"]["marks_unsure"]
    assert_equal [ %w[ TASK-0001 TASK-0003 TASK-0005 OPP-0001 ], [] ], named(bring(folder), "marks_uncollected", "marks_unsure")
  end

  test "says that it cannot tell when Brain 2 did not say how it wrote them, or one does not read" do
    unsaid = marked(nil, nil, "todo.md" => "- [x] TASK-0001 Assar\n- [ ] TASK-0002 Limpar\n", "records/actions/TASK-0003.md" => "status: fazendo\n", "records/actions/TASK-0005.md" => "status: fazendo\n",
      "records/actions/TASK-0002.md" => "status: feita\n")
    assert_equal({ "marks_uncollected" => %w[ TASK-0001 TASK-0003 TASK-0002 ].sort, "marks_unsure" => %w[ FRESH ] }, look(unsaid)["set_aside"].slice("marks_uncollected", "marks_unsure").transform_values { it["names"].sort })

    outside = Pathname(@instances).join("fora.md").tap { it.write("- [x] TASK-0001\n") }
    [ ->(at) { at.binwrite("- [x] TASK-0001 caf\xE9\n".b) }, ->(at) { at.make_symlink(outside) }, ->(at) { at.mkpath } ].each do |spoil|
      folder = marked({ "TASK-0001" => false }, {}, {})
      spoil.call(folder.join("vault/FRESH/todo.md"))
      assert_equal %w[ marks_unsure ], look(folder)["set_aside"].keys
    end
  end

  test "says nothing of screens with no mark of his, nor of a folder with none" do
    assert_empty look(marked({ "TASK-0001" => false }, {}, "todo.md" => "- [ ] TASK-0001 Assar\n"))["set_aside"]
    assert_empty look(instance([ owner_added ]))["set_aside"]
  end

  private
    # Six tasks, the third and the fourth closed, and two opportunities.
    def marked(todo, records, screens)
      lines = [ owner_added, event(2, "area.added", id: "producao", data: { "name" => "Produção" }) ]
      lines += (1..6).map { |n| event(2 + n, "action.opened", id: "TASK-000#{n}", data: { "title" => "Tarefa #{n}", "owner" => "voce" }) }
      lines += [ 3, 4 ].map { |n| event(6 + n, "action.closed", id: "TASK-000#{n}", data: { "how" => "ok" }) }
      lines += (1..2).map { |n| event(10 + n, "opportunity.added", id: "OPP-000#{n}", data: { "title" => "Ideia #{n}", "area" => "producao" }) }

      instance(lines) do |root|
        fresh = root.join("vault/FRESH").tap(&:mkpath)
        fresh.join(".render-state.json").write({ "todo" => todo, "records" => records }.to_json) if todo
        screens.each { |path, text| fresh.join(path).tap { it.dirname.mkpath }.write(text) }
      end
    end
end
