require "test_helper"

# A refusal is worded when it is read, each text inside it too, so a rule broken before the app has its locale and its texts
# (a start's first moments, #375) still says why in PT-BR.
class Brain::Extensions::RefusedTest < ActiveSupport::TestCase
  setup do
    @registry = Brain::Extensions::Registry.new
    @manifest = Brain::Extensions::Manifest.new({ "name" => "forno_demo", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "records" => [ "fornada" ] })
    @points = Brain::Extensions::Points.new(@registry, @manifest, root: Rails.root)
  end

  test "says in PT-BR what was refused before the locale was set, with the names of the point and of the Core" do
    { "Extensão forno_demo: skill 'Fora do molde' é inválido." => -> { @points.skill("Fora do molde") },
      "Extensão forno_demo: o prefixo TASK já é de o Core." => -> { @points.record_type("fornada", model: "FornoDemo::Fornada", prefix: "TASK") },
      "Extensão forno_demo: comando 'forno_demo.assar' já foi registrado por forno_demo." => -> { 2.times { @registry.register(:command, extension: "forno_demo", key: "forno_demo.assar") } }
    }.each do |sentence, broken|
      refused = I18n.with_locale(:en) { assert_raises(Brain::Extensions::Refused, &broken) }

      assert_equal sentence, refused.message
      assert_equal({ code: "validation", message: sentence }, refused.to_h.slice(:code, :message))
    end
  end

  test "keeps the reason, the field and the circle of dependencies as they were raised" do
    refused = Brain::Extensions::Refused.new(:dependency_cycle, field: "requires", extension: "forno_demo", cycle: "forno_demo → massa_demo")

    assert_equal [ :dependency_cycle, "requires", %w[ forno_demo massa_demo ] ], [ refused.reason, refused.details[:field], refused.cycle ]
    assert_match "(forno_demo → massa_demo)", refused.message
  end
end
