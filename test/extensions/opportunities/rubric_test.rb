require "test_helper"

# Opportunity::Rubric, the single source of the ICE rubric (Brain 2's ice_rubric.py and test_ice_rubric.py): what each
# score means on each axis, the discount rules and the link to the success measures. It guides; the model validates.
class Opportunities::RubricTest < ActiveSupport::TestCase
  Rubric = Opportunities::Opportunity::Rubric

  test "has three axes with five levels each, every level with its criterion, anchor and link" do
    assert_equal %w[ impact confidence ease ], Rubric::AXES

    Rubric::AXES.each do |axis|
      rubric = Rubric.axis(axis)
      assert_equal [ 5, 4, 3, 2, 1 ], rubric[:levels].map { it[:n] }, axis
      rubric[:levels].each do |level|
        %i[ criterion anchor link ].each { |part| assert level[part].strip.present?, "#{axis}.#{level[:n]} sem #{part}" }
      end
      assert rubric[:question].end_with?("?"), axis
      assert rubric[:rules].any?, axis
    end
  end

  test "offers short, unique dropdown labels, the empty choice first, then 5 to 1" do
    Rubric::AXES.each do |axis|
      options = Rubric.options(axis)
      assert_equal 6, options.size, axis
      assert_equal [ "", "— escolha —" ], options.first, axis
      assert_equal %w[ 5 4 3 2 1 ], options.drop(1).map(&:first), axis

      labels = options.drop(1).map(&:last)
      assert_equal 5, labels.uniq.size, axis
      labels.each do |label|
        assert_operator label.size, :<=, 56, "#{axis}: rótulo longo demais: #{label}"
        assert label.first.match?(/\d/) && label.include?(" · "), "#{axis}: rótulo sem nota: #{label}"
      end
    end
  end

  test "describes a score as its criterion and its anchor" do
    assert_includes Rubric.describe("impact", 5), "mais de 40h"
    assert_includes Rubric.describe("confidence", 5), "[doc]"
    assert_includes Rubric.describe("ease", "5"), "dias"
    assert_equal "", Rubric.describe("impact", 9)
    assert_raises(ArgumentError) { Rubric.describe("impact", true) }
    assert_raises(ArgumentError) { Rubric.describe("impact", "cinco") }
    assert_raises(KeyError) { Rubric.options("tamanho") }
  end

  test "hints an impact from the declared hours, by Brain 2's bands" do
    assert_nil Rubric.hint_from_hours(nil)
    { 41 => 5, 40 => 4, 20 => 4, 19.5 => 3, 10 => 3, 5 => 2, 4.9 => 1, 0 => 1 }.each do |hours, hint|
      assert_equal hint, Rubric.hint_from_hours(hours), hours.inspect
    end
  end

  test "writes every level in Markdown, with no empty cell" do
    markdown = Rubric.as_markdown

    assert_includes markdown, "| Nota | Critério |"
    Rubric::AXES.each do |axis|
      rubric = Rubric.axis(axis)
      assert_includes markdown, rubric[:question]
      rubric[:levels].each { |level| level.values_at(:criterion, :anchor, :link).each { assert_includes markdown, it } }
    end
    assert_not_includes markdown, "||"
    Rubric.success_measures.each { |key, text| assert_includes markdown, "(#{key}) #{text}" }
  end

  test "is a plain structure, its axes in order and its levels from 5 to 1" do
    rubric = JSON.parse(Rubric.to_h.to_json)

    assert_equal Rubric::AXES, rubric["axes"].keys
    Rubric::AXES.each { assert_equal [ 5, 4, 3, 2, 1 ], rubric["axes"][it]["levels"].pluck("n"), it }
    assert_equal 4, rubric["success_measures"].size
  end

  test "stays generic, with nothing of an owner in it" do
    everything = Rubric.as_markdown + Rubric.to_h.inspect

    [ "Projeto 2", "CAC", "45 dias", "PROJ-", "OPP-", "TASK-", "DEC-", "voce", "example", "/Users/" ].each do
      assert_not_includes everything, it
    end
    assert_no_match(/@[a-z0-9-]+\.[a-z]/i, everything, "no address of anyone")
    assert_empty Person.pluck(:name).select { everything.include?(it) }, "no person's name"
  end

  test "is the one source of the score's range" do
    assert_equal (1..5), Rubric::RANGE
    assert_equal Rubric::RANGE.to_a.reverse, Rubric.levels
  end
end
