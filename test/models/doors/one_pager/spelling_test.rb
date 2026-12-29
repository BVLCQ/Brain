require "test_helper"

# How a one-pager names Brain's own records to whoever reads it on Drive: each with its title, and one that has a one-pager with the address of it (P6-06c, P6-06g).
class Doors::OnePager::SpellingTest < ActiveSupport::TestCase
  THERE = "https://docs.google.com/document/d/one-pager-do-levain-demo/edit"
  LEVAIN = "OPP-0092: Lembrete automático do levain"

  setup { acting_as(:owner) { extensions(:opportunities).turn_on } }

  test "leads to the one-pager of a record it names, once in each text, with the address written out" do
    assert_equal "junta com #{LEVAIN} (#{THERE}), e #{LEVAIN} vem antes", spelled("junta com OPP-0092, e opp-0092 vem antes")
    assert_equal "junta com #{LEVAIN} (#{THERE})", spelled("junta com #{LEVAIN}")
    assert_equal "junta com #{LEVAIN} (#{THERE})", spelled("junta com #{LEVAIN} (#{THERE})"), "it is there already"
  end

  test "leads nowhere from its own one-pager, nor to one that has none" do
    assert_equal "como em #{LEVAIN}", spelled("como em OPP-0092", within: "OPP-0092")
    assert_equal "OPP-0091: Encomendas de Natal por mensagem e OPP-0404", spelled("OPP-0091 e OPP-0404")
    assert_equal LEVAIN, Doors::OnePager::Spelling.new([ "OPP-0092" ]).of("OPP-0092", within: "OPP-0091")
  end

  test "asks once where they are, for the records its texts name, and leaves an address alone" do
    asked = []
    texts = [ "OPP-0092 e TASK-0901", "https://padaria.example/OPP-0091", "OPP-0092" ]
    spelling = Doors::OnePager::Spelling.new(texts, addresses: ->(codes) { asked << codes and {} })

    assert_equal texts[1], spelling.of(texts[1], within: nil)
    assert_equal [ %w[ OPP-0092 TASK-0901 ] ], asked
  end

  private
    def spelled(text, within: "OPP-0091") = Doors::OnePager::Spelling.new([ text ], addresses: ->(codes) { { "OPP-0092" => THERE }.slice(*codes) }).of(text, within:)
end
