require "test_helper"

# The setup wizard's state and what Você e sua rotina writes (spec/08 §4, P8-04a): progress read from the records, the
# owner created once and by him alone, and his name as he typed it.
class SetupTest < ActiveSupport::TestCase
  include TestExtension

  test "is a first run only while nobody is the owner, and an unreadable table is none" do
    assert_not Setup.first_run?
    forget_the_owner
    assert_predicate Setup, :first_run?

    Person.define_singleton_method(:exists?) { |*| raise ActiveRecord::StatementInvalid, "database disk image is malformed" }
    assert_not Setup.first_run?
  ensure
    Person.singleton_class.remove_method(:exists?)
  end

  test "reads a step's state from what it wrote, each part on its own" do
    voce = Setup.new.find("voce")
    settled = -> { Setup.new.settled?(voce) }

    assert_not settled.call, "the profile is still missing"
    introduce(name: "Você (demo)", called: "Você (demo)")
    assert settled.call

    shifts = Shift.all.map(&:attributes)
    Shift.delete_all
    assert_not settled.call, "his last shift went, on Rotina"
    Shift.insert_all(shifts)
    forget_the_owner
    assert_not settled.call, "nobody is the owner"
  end

  test "resumes at the step he saw last, else at what is missing" do
    assert_equal "voce", Setup.new.resume.key
    assert_equal "inicio", Setup.new.resume("inicio").key
    assert_equal "voce", Setup.new.resume("memoria").key, "a step that is not there is no place to go"
    introduce(name: "Você (demo)", called: "Você (demo)")
    assert_equal "sobre", Setup.new.resume.key
    Profile.first.update_columns(about: "Cuido da padaria.")
    assert_equal Setup.new.steps.last, Setup.new.resume, "nothing is missing"

    forget_the_owner
    assert_equal "voce", Setup.new.resume.key, "a Brain in use has nothing to start from zero"
    assert_equal "inicio", Setup.new.resume("inicio").key
  end

  # An empty Brain, then one row of each kind of work alone: any of them says Brain is in use, a shift or an area does not.
  test "begins at Boas-vindas only on a Brain with no work in it" do
    work = [ Person, Task, Goal, Decision, Win, Original ]
    held = []
    work.each { |model| model.define_singleton_method(:exists?) { |*| held.include?(model) } }

    assert_not Setup.used?
    assert_equal "inicio", Setup.new.resume.key
    assert Shift.exists? && Area.exists?
    (work - [ Person ]).each do |model|
      held.replace [ model ]
      assert Setup.used?, model.name
      assert_equal "voce", Setup.new.resume.key, model.name
    end
    Task.define_singleton_method(:exists?) { |*| raise ActiveRecord::StatementInvalid, "database disk image is malformed" }
    held.clear
    assert Setup.used?, "what cannot be read is not taken for nothing"
  ensure
    work.each { it.singleton_class.remove_method(:exists?) }
  end

  test "knows a step's key, its extension on or off, and no other" do
    assert_equal [ true ] * 6, %w[ inicio voce memoria maquina pronto batches ].map { Setup.known?(it) }
    [ nil, "", "conversa", "/configuracao/voce", 1, [ "voce" ] ].each { |other| assert_not Setup.known?(other), other.inspect }
  end

  test "lists only the steps that are built, and an extension's while it is on" do
    assert_equal %w[ inicio voce sobre agente extensoes conectores maquina app planejamento pronto ], Setup.new.steps.map(&:key)
    turn_on_test_extension
    assert_equal %w[ inicio voce sobre agente extensoes conectores batches maquina app planejamento pronto ], Setup.new.steps.map(&:key)
    turn_off_test_extension
    assert_equal %w[ inicio voce sobre agente extensoes conectores maquina app planejamento pronto ], Setup.new.steps.map(&:key)
  end

  test "offers another way to begin while its extension is off, and its step once it is on" do
    assert_equal %w[ brain2 ], Setup.new.beginnings.map(&:key), "the import's, by its extension (P9-01b)"

    register_a_beginning
    assert_equal %w[ brain2 mudanca ], Setup.new.beginnings.map(&:key).sort
    assert_equal %w[ inicio voce sobre agente extensoes conectores maquina app planejamento pronto ], Setup.new.steps.map(&:key)
    turn_on_test_extension
    assert_equal %w[ inicio mudanca voce sobre agente extensoes conectores batches maquina app planejamento pronto ], Setup.new.steps.map(&:key)
  end

  test "creates the owner and his profile together, his full name as an alias" do
    forget_the_owner

    assert_difference -> { Person.count } => 1, -> { Profile.count } => 1, -> { Event.count } => 2 do
      assert introduce(name: "Você da Silva-demo", called: "Mestre-demo", role: "sócio-padeiro", email: "voce@example.com").errors.empty?
    end
    assert_equal [ "mestre-demo", "Mestre-demo", [ "Você da Silva-demo" ] ], [ Person.owner.slug, Person.owner.name, Person.owner.aliases.map(&:name) ]
    assert_equal [ "Você da Silva-demo", "sócio-padeiro", "voce@example.com" ], Profile.current.values_at(:name, :role, :email)
    assert_equal %w[ person_introduced profile_created ], Event.last(2).map(&:action).sort
    assert_not_predicate Event.find_by!(action: "person_introduced"), :undoable?
  end

  # Both were read before either was sent: the second finds the owner the first one made, and corrects him.
  test "makes one owner of two tabs" do
    forget_the_owner
    first, second = %w[ Mestre-demo Chefe-demo ].map { Setup::Introduction.new(name: "Você da Silva-demo", called: it) }

    acting_as(:owner) { [ first, second ].each { assert it.save } }
    assert_equal [ "Chefe-demo" ], Person.where(owner: true).map(&:name)
    assert_equal "mestre-demo", Person.owner.slug, "his code is kept"
  end

  test "writes one profile when the request had read there was none" do
    Profile.cache do
      assert_predicate Profile.current, :new_record?
      Profile.connection.raw_connection.execute("INSERT INTO profiles (name, created_at, updated_at) VALUES ('Você (demo)', '2026-08-11', '2026-08-11')")
      assert introduce(name: "Você da Silva-demo", called: Person.owner.name).errors.empty?
    end
    assert_equal [ "Você da Silva-demo" ], Profile.pluck(:name)
  end

  test "renames the owner with an undo, and records nothing when nothing changed" do
    introduce(name: "Você (demo)", called: "Você (demo)")
    assert_no_difference(-> { Event.count }) { introduce(name: "Você (demo)", called: " Você  (demo) ") }

    introduce(name: "Você (demo)", called: "Mestre-demo")
    assert_equal "Mestre-demo", Person.owner.name
    acting_as(:owner) { Event.where(action: "person_renamed").last.undo }
    assert_equal "Você (demo)", Person.owner.name
  end

  test "lets nobody but the owner in person say who the owner is" do
    forget_the_owner

    %i[ relay agent unattended system ].each do |who|
      assert_no_difference [ -> { Person.count }, -> { Profile.count }, -> { Event.count } ], who.to_s do
        error = assert_raises(Brain::Error::ForbiddenPresence, who.to_s) { introduce(as: who, name: "Você (demo)", called: "Você") }
        assert_match(/só ele diz/, error.message)
      end
    end
  end

  test "says everything that is missing at once, and writes nothing" do
    forget_the_owner
    Shift.delete_all

    assert_no_difference [ -> { Person.count }, -> { Profile.count }, -> { Event.count } ] do
      assert_equal({ name: "Preencha o seu nome para continuar", called: "Diga como você quer ser chamado", email: "Confira o e-mail: falta algo antes ou depois do @",
        shifts: "Cadastre pelo menos um turno de trabalho" }, introduce(name: "\u2028 \u0085", called: "\u2029", email: "voce@").errors)
    end
  end

  test "takes each field up to its limit and refuses one character more" do
    Setup::Introduction::LIMITS.except(:email).each do |field, limit|
      whole = { name: "Você (demo)", called: "Você (demo)" }
      assert_empty introduce(**whole, field => "a" * limit).errors, field
      assert_equal({ field => "Use até #{limit} caracteres" }, introduce(**whole, field => "a" * (limit + 1)).errors)
    end
    assert_equal({ email: "Use até 320 caracteres" }, introduce(name: "a", called: "a", email: "#{"a" * 310}@example.com").errors)
  end

  test "gives the owner a code whatever his name is" do
    { "山田-山田" => "voce-2", "nova" => "voce-2", "Marina-demo" => "marina-demo-2", "Você\u2028da\u0085Silva\u2029" => "voce-da-silva",
      "<script>alert(1)</script>" => "script-alert-1-script", "eu" => "eu", "a" * 200 => "a" * 48 }.each do |called, slug|
      Person.transaction do
        forget_the_owner
        assert_empty introduce(name: called, called:).errors, called
        assert_equal [ slug, called.squish ], [ Person.owner.slug, Person.owner.name ]
        raise ActiveRecord::Rollback
      end
    end
  end

  test "takes only a step's address to come back to" do
    assert_equal "/configuracao/voce", Setup::Step.address("/configuracao/voce")
    [ nil, "", "/configuracao", "/configuracao/", "/configuracao/../tarefas", "/configuracao/voce?x=1", "/configuracao/voce\n", "//evil.example.com/configuracao/voce",
      "http://evil.example.com/configuracao/voce", "/configuracoes/rotina", "/", [ "/configuracao/voce" ], { "a" => "b" } ].each do |other|
      assert_nil Setup::Step.address(other), other.inspect
    end
  end

  private
    # A Brain nobody has introduced himself to: the cast's owner becomes someone he added.
    def forget_the_owner
      Person.where(owner: true).update_all(owner: false)
    end

    def introduce(as: :owner, **fields)
      Setup::Introduction.new(**fields).tap { |introduction| acting_as(as) { introduction.save } }
    end

    def register_a_beginning
      registry = Brain::Extensions.registry
      Brain::Extensions::Points.new(registry, registry.manifest("batches")).wizard_step :mudanca, label: "batches.wizard.label", template: "batches/wizard/step", at: :inicio
    end
end
