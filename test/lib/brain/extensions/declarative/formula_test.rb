require "test_helper"

# The formulas of a package (P7-01d, R1, ADR-0030 item 17): a language with nothing in it to call or to reach, judged as it is
# read, whose answer is exact and the same wherever it is worked out.
class Brain::Extensions::Declarative::FormulaTest < ActiveSupport::TestCase
  Formula = Brain::Extensions::Declarative::Formula

  NAMES = { "paes" => :number, "total" => :number, "pago" => :boolean, "entrega" => :date, "cliente" => :text, "itens" => [ :number ], "dias" => [ :date ] }.freeze
  VALUES = { "paes" => 3r, "total" => "42.50".to_r, "pago" => true, "entrega" => Date.new(2026, 12, 30), "cliente" => "Heitor-demo", "itens" => [ "0.1".to_r, nil, "0.2".to_r ], "dias" => [] }.freeze
  TODAY = Date.new(2026, 12, 26)

  test "works out each operation, exactly" do
    {
      "1 + 2 * 3" => 7, "(1 + 2) * 3" => 9, "10 - 4 - 3" => 3, "2 * -3" => -6, "--2" => 2, "7 % 3" => 1, "-7 % 3" => 2, "1 / 3 * 3" => 1, "0.1 + 0.2 = 0.3" => true,
      "total * paes" => "127.5".to_r, "SUM(itens)" => "0.3".to_r, "SUM(itens, 1, paes)" => "4.3".to_r, "AVG(itens)" => "0.15".to_r, "COUNT(itens)" => 2, "COUNT(dias)" => 0, "SUM(itens) = 0.3" => true,
      "MIN(paes, 2)" => 2, "MAX(entrega, TODAY())" => Date.new(2026, 12, 30), "ROUND(2.5, 0)" => 3, "ROUND(-2.5, 0)" => -3, "ROUND(1.005, 2)" => "1.01".to_r, "ABS(-2)" => 2,
      "entrega - TODAY()" => 4, "entrega > TODAY()" => true, "IF(pago, 'sim', 'não')" => "sim", "NOT(pago)" => false, "AND(pago, paes >= 3)" => true, "OR(FALSE, paes != 3)" => false,
      "CONCAT(cliente, ' ', 'x')" => "Heitor-demo x", "cliente = 'heitor-demo'" => false, "\n paes\n" => 3
    }.each { |text, answer| assert_equal answer, value(text), text }
  end

  test "has an answer for what is empty" do
    none = VALUES.transform_values { nil }.merge("itens" => [ nil ], "dias" => [])
    {
      "paes + 1" => nil, "-paes" => nil, "paes < 1" => nil, "entrega - TODAY()" => nil, "ROUND(paes, 2)" => nil, "MIN(paes, total)" => nil, "AVG(itens)" => nil, "MAX(dias)" => nil, "SUM(itens)" => 0,
      "paes = 0" => false, "paes != 0" => true, "paes = total" => true, "IF(pago, 1, 2)" => 2, "NOT(pago)" => true, "AND(pago, TRUE)" => false, "IF(entrega < TODAY(), 1, 2)" => 2,
      "EMPTY(cliente)" => true, "EMPTY(itens)" => true, "EMPTY(0)" => false, "cliente = ''" => true, "CONCAT(cliente, '')" => nil, "CONCAT(cliente, 'x')" => "x"
    }.each { |text, answer| answer.nil? ? assert_nil(value(text, none), text) : assert_equal(answer, value(text, none), text) }
  end

  test "refuses everything that is not of the language" do
    [ "", " ", "cliente.length", "cliente&.size", "paes .to_s", "1.to_s", "Kernel", "File", "Object()", "ENV", "::File", "eval(1)", "system('ls')", "`ls`", "\#{1}", "'a' + 'b'", "\"a\"", "$x", "@x", "self", "nil", "class", "send(1)",
      "paes = 1; 2", "paes[0]", "{}", "paes = > 1", "x -> 1", "1 ** 2", "1 << 2", "a ? 1 : 2", "!pago", "pago && pago", "1e5", "0x10", "1_000", "1.", ".5", "1..2", "１", "páes", "PAES", "Paes", "sum(1)", "Sum(1)", "if(pago, 1, 2)", "# x",
      "outro", "(1", "1)", "1 2", "1 +", "* 2", "SUM", "SUM(", "SUM(1,)", "SUM(,1)", "TODAY", "1,2", "'x", "'a\nb'", "'a\u2028b'", "'a\u2029b'", "'a\u0085b'", "'a\u202Eb'", "'a\eb'", "'a”b'", "paes\u00A0+ 1", "paes\u2028+ 1", "paes\t+ 1", "1\u0000", 5, nil, [ "1" ] ]
      .each { |text| assert_invalid text }
  end

  test "judges what each operation takes before any value is there" do
    [ "cliente + 1", "paes + cliente", "entrega + 1", "entrega - 1", "TODAY() + TODAY()", "-cliente", "-entrega", "cliente < 'x'", "pago < TRUE", "paes = cliente", "entrega = '2026-12-30'", "itens = itens", "itens + 1", "paes < 1 < 2",
      "IF(paes, 1, 2)", "IF(pago, 1)", "IF(pago, 1, 'x')", "IF()", "AND()", "AND(1)", "NOT()", "NOT(1)", "NOT(pago, pago)", "SUM()", "SUM(cliente)", "SUM(dias)", "AVG(pago)", "MIN()", "MIN(cliente)", "MAX(paes, entrega)", "ABS(pago)", "ABS(itens)",
      "ROUND(1)", "ROUND(1, 7)", "ROUND(1, -1)", "ROUND(1, 0.5)", "ROUND(1, paes)", "ROUND(1, 'x')", "TODAY(1)", "EMPTY()", "EMPTY(1, 2)", "COUNT()", "CONCAT()", "CONCAT(1)" ].each { |text| assert_invalid text }
  end

  test "reads up to each bound, and refuses what passes it" do
    assert_equal 1, value("1".ljust(2_000))
    assert_invalid "1".ljust(2_001)

    assert_equal 100, value(Array.new(100, "1").join("+") + " ")
    assert_invalid Array.new(101, "1").join("+")

    assert_equal 1, value("#{"(" * 31}1#{")" * 31}")
    [ "#{"(" * 32}1#{")" * 32}", "#{"-" * 32}1", "#{"ABS(" * 32}1#{")" * 32}" ].each { |text| assert_invalid text }

    assert_equal "a" * 200, value("'#{"a" * 200}'")
    assert_invalid "'#{"a" * 201}'"
    assert_equal 999_999_999_999, value("999999999999")
    assert_invalid "1000000000000"
    assert_invalid "0.1234567"
  end

  test "has no answer, and says why, for what no number is" do
    { "1 / 0" => :zero_division, "1 % 0" => :zero_division, "paes / (paes - 3)" => :zero_division, Array.new(7, "999999999999").join("*") => :too_large, Array.new(16, "(1 / 999983)").join("*") => :too_large,
      "SUM(itens, 1 / 0)" => :zero_division }.each { |text, reason| assert_equal reason, assert_raises(Formula::Failed, text) { value(text) }.reason, text }

    assert_equal 1, value("IF(paes = 3, 1, 1 / 0)"), "what is not chosen is not worked out"
    assert_equal false, value("AND(FALSE, 1 / 0 = 1)")
  end

  test "bounds the text it makes and the steps it takes" do
    long = VALUES.merge("cliente" => "é" * 1_000)
    assert_equal 1_000, value("cliente", long).length
    [ "CONCAT(cliente, 'x')", "EMPTY(CONCAT(cliente, 'x'))" ].each { |text| assert_equal :too_long, assert_raises(Formula::Failed) { value(text, long) }.reason }
    assert_equal :too_long, assert_raises(Formula::Failed) { value("cliente", long.merge("cliente" => "é" * 1_001)) }.reason

    assert_equal 9_998, value("SUM(itens)", VALUES.merge("itens" => [ 1r ] * 9_998))
    assert_equal :too_many, assert_raises(Formula::Failed) { value("SUM(itens)", VALUES.merge("itens" => [ 1r ] * 9_999)) }.reason
  end

  test "writes a number as a text, half away from zero" do
    { [ 5/2r, 0 ] => "3", [ -5/2r, 0 ] => "-3", [ "1.005".to_r, 2 ] => "1.01", [ "-0.004".to_r, 2 ] => "0.00", [ "-0.005".to_r, 2 ] => "-0.01", [ 1/3r, 6 ] => "0.333333", [ 100r, 2 ] => "100.00" }
      .each { |given, text| assert_equal text, Formula.decimal(*given), given.inspect }
  end

  private
    def value(text, values = VALUES) = Formula.new(text, names: NAMES).value(values.method(:fetch), today: TODAY)

    def assert_invalid(text)
      assert_raises(Formula::Invalid, text.inspect) { Formula.new(text, names: NAMES) }
    end
end
