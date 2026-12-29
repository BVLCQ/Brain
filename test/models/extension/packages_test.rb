require "test_helper"
require "support/reading_package"

# Who turns a package on, and when one is on (P7-01b, ADR-0030 items 5, 6 and 8): one that brings a skill, a text his agents
# follow, only by the owner himself, who was shown it as it is now; and one whose package is not loaded, never.
class Extension::PackagesTest < ActiveSupport::TestCase
  include ReadingPackage

  test "turns a package with a skill on only by the owner in person, with what he was shown, and one without by any voice present" do
    write_package
    write_package("vitrine_demo", skill: nil)

    with_packages do
      shown = Extension::Activation.new("pedidos_demo").skills.map(&:token)
      %i[ agent relay unattended ].each do |who|
        assert_raises(Brain::Error::ForbiddenPresence) { acting_as(who) { Extension.turn_on("pedidos_demo", skills: shown, **provenance_of(who)) } }
      end
      [ [], [ "pedidos_demo@#{"0" * 64}" ] ].each do |skills|
        assert_equal :skills_unshown, assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension.turn_on("pedidos_demo", skills:) } }.reason
      end
      assert_not Extension.exists?(name: "pedidos_demo")

      acting_as(:owner) { Extension.turn_on("pedidos_demo", skills: shown) }
      assert Brain::Extensions.on?("pedidos_demo")
      acting_as(:agent) { Extension.turn_on("vitrine_demo", **provenance_of(:agent)) }
      assert Brain::Extensions.on?("vitrine_demo")
    end
  end

  test "asks for the skills of the whole chain, and never turns one on straight from its switch" do
    write_package
    write_package("rota_demo", skill: nil, manifest: { "requires" => { "pedidos_demo" => ">=1.0" } })
    write_package("vitrine_demo", skill: nil)

    with_packages do
      activation = Extension::Activation.new("rota_demo")
      assert_equal [ [ "pedidos_demo" ], false, true ], [ activation.skills.map(&:extension), activation.immediate?, Extension::Activation.new("vitrine_demo").immediate? ]
      assert_not Extension::Activation.new("pedidos_demo").immediate?
      assert_includes activation.permissions, "Traz 1 skill, um texto que o agente segue: pedidosdemo"
      assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { Extension.turn_on("rota_demo") } }

      turn_on_package("rota_demo")
      assert_equal %w[ pedidos_demo rota_demo ], Extension.on.order(:name).pluck(:name)
    end
  end

  test "says first, by itself, that a package reads what is most his, and never turns that one on straight from its switch" do
    write_package("vitrine_demo", skill: nil, manifest: { "reads" => %w[ tasks originals transcripts memory.read narratives ] })
    write_package("balcao_demo", skill: nil, manifest: { "reads" => %w[ tasks shifts ] })

    with_packages do
      activation = Extension::Activation.new("vitrine_demo")
      assert_equal [ false, true ], [ activation.immediate?, Extension::Activation.new("balcao_demo").immediate? ]
      assert_equal [ "Atenção, lê o que é mais seu: os documentos originais, as transcrições das reuniões, a memória e os resumos que os agentes escrevem", "Lê tarefas" ], activation.permissions
      assert_equal [ "Lê tarefas e os turnos" ], Extension::Activation.new("balcao_demo").permissions
      assert_nil Extension::Permissions.new([ Brain::Extensions.registry.manifest("focus") ]).sensitive
    end
  end

  test "says the records of an extension that hold what agents wrote as it says what is most his, and those of another as the rest" do
    write_package("vitrine_demo", skill: nil, manifest: { "requires" => { "reports" => ">=1.0" }, "reads" => %w[ tasks reports.report ] })
    write_reading("fichas_demo")
    write_package("balcao_demo", skill: nil, manifest: { "requires" => { "fichas_demo" => ">=1.0" }, "reads" => %w[ fichas_demo.ficha ] })

    with_packages do
      turn_on "reports", "fichas_demo"
      activation = Extension::Activation.new("vitrine_demo")
      assert_equal [ "Atenção, lê o que é mais seu: os registros de Relatórios", "Lê tarefas" ], activation.permissions
      assert_equal [ false, true ], [ activation.immediate?, Extension::Activation.new("balcao_demo").immediate? ]
      assert_equal [ true, false, false ], %w[ reports.report reports.outro fichas_demo.ficha ].map { Extension::Permissions.sensitive?(it) }
    end
  end

  test "undoes a turning off by his hand while the text is the one he was shown, and by nobody else" do
    write_package
    with_packages do
      turn_on_package
      extension = Extension.find_by!(name: "pedidos_demo")
      off = -> { acting_as(:owner) { extension.reload.turn_off }; extension.events.where(action: "extension_disabled").last }

      gone = off.call
      %i[ agent relay unattended ].each { |who| assert_raises(Brain::Error) { acting_as(who) { gone.undo(**provenance_of(who)) } } }
      assert_not extension.reload.enabled
      acting_as(:owner) { gone.undo }
      assert extension.reload.enabled
      off.call
    end

    write_package(body: "Mudou.")
    with_packages do
      event = Extension.find_by!(name: "pedidos_demo").events.where(action: "extension_disabled").last
      assert_match(/ainda não viu/, assert_raises(Brain::Error) { acting_as(:owner) { event.undo } }.message)
    end
  end

  test "stays on when its text changes, and serves it to nobody until he in person reads and accepts it" do
    write_package
    with_packages { turn_on_package }
    [ { body: "Mudou." }, { body: "Mudou.", files: { "mcp/prompts/pedidosdemo.md" => skill_text("pedidosdemo", body: "Mudou.", description: "Outra") } } ].each do |change|
      write_package(**change)
      with_packages do
        row = Extension.find_by!(name: "pedidos_demo")
        card = -> { Extension::InstalledList.new.others.find { it.name == row.name } }
        shown = Extension::Activation.new(row.name).skills.map(&:token)
        assert_equal [ [], [ row.name ], true, true ], [ Extension::Skills.offered, Extension::Skills.unread.map(&:extension), card.call.on, card.call.switchable? ]
        assert_equal [ [ I18n.t("extensions.errors.skills_changed"), :skills ] ], card.call.errors.map { [ it.message, it.fix ] }

        %i[ agent relay unattended ].each do |who|
          assert_raises(Brain::Error::ForbiddenPresence) { acting_as(who) { row.turn_on(skills: shown, **provenance_of(who)) } }
        end
        assert_raises(Brain::Extensions::Refused) { acting_as(:owner) { row.turn_on } }
        assert_empty Extension::Skills.offered

        assert_empty acting_as(:owner) { row.turn_on(skills: shown) }
        event = row.events.order(:id).last
        assert_equal [ "extension_skills_accepted", { "extension" => row.name, "skills" => shown.sole } ], [ event.action, event.particulars ]
        assert_raises(Brain::Error) { acting_as(:owner) { event.undo } }
        assert_equal [ shown, [], [] ], [ Extension::Skills.offered.map(&:token), Extension::Skills.unread, card.call.errors ]
        assert_no_difference(-> { Event.count }) { acting_as(:agent) { row.turn_on(**provenance_of(:agent)) } }

        off = acting_as(:owner) { row.turn_off; row.events.order(:id).last }
        acting_as(:owner) { off.undo }
        assert_equal shown, Extension::Skills.offered.map(&:token), "what he accepted last is what the undo knows"
      end
    end
  end

  test "asks him for a skill that came after an agent turned the package on" do
    write_package(skill: nil)
    with_packages { acting_as(:agent) { Extension.turn_on("pedidos_demo", **provenance_of(:agent)) } }
    write_package
    with_packages do
      assert_equal [ [], [ "pedidos_demo" ] ], [ Extension::Skills.offered, Extension::Skills.unread.map(&:extension) ]
      turn_on_package
      assert_equal [ "pedidos_demo" ], Extension::Skills.offered.map(&:extension)
    end
  end

  test "never runs a package under the name of a native extension whose folder went and whose row stayed on" do
    row = Extension.create!(name: "pedidos_demo", kind: "native_local", version: "1.0.0", enabled: true)
    write_package

    with_packages do
      assert_not Brain::Extensions.on?("pedidos_demo")
      assert_empty Brain::Extensions.slots(:skill)
      assert_nil row.manifest
      card = Extension::InstalledList.new.others.find { it.name == "pedidos_demo" }
      assert_equal [ "Demo pedidos_demo", false, false, "O nome “pedidos_demo” já é do Brain ou de outra extensão. O pacote precisa de outro." ],
        [ card.title, card.on, card.switchable?, card.errors.sole.message ]
      assert_includes Health::Checks.packages.map(&:check), "pedidos_demo.package"
    end
  end

  test "is off everywhere while its package is gone, keeps his switch, and still turns off" do
    dir = write_package
    with_packages { turn_on_package }
    FileUtils.rm_rf(dir)

    with_packages do
      row = Extension.find_by!(name: "pedidos_demo")
      assert_equal [ true, false ], [ row.enabled, Extension.on.exists?(name: row.name) ]
      card = Extension::InstalledList.new.others.find { it.name == row.name }
      assert_equal [ false, [ I18n.t("extensions.errors.package_missing") ] ], [ card.on, card.errors.map(&:message) ]
      assert_equal [ "pedidos_demo" ], acting_as(:owner) { row.turn_off }
      assert_not row.reload.enabled
    end
  end
end
