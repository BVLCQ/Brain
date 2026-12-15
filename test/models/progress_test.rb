require "test_helper"

class ProgressTest < ActiveSupport::TestCase
  include TaskTestHelper

  Item = Data.define(:state, :weight) do
    def done? = state == "feito"
    def cancelled? = state == "cancelado"
  end

  # test_brain.py::PlanningTests::test_parse_and_progress: a done deliverable of weight 2 beside a pending one of weight
  # 1 is 67%, one of two by count.
  test "weighs the done deliverables against those not cancelled" do
    progress = Progress.of([ Item.new("feito", 2), Item.new("nao-iniciado", 1) ])

    assert_equal [ 67, 1, 2, 2, 3 ], [ progress.pct, progress.done, progress.total, progress.weight_done, progress.weight_total ]
    assert_equal "67% (1/2), peso 2/3", progress.label
  end

  test "leaves the cancelled deliverables out of the count, whatever they weigh" do
    progress = Progress.of([ Item.new("feito", 1), Item.new("cancelado", 9), Item.new("em-andamento", 1) ])

    assert_equal [ 50, 1, 2 ], [ progress.pct, progress.done, progress.total ]
    assert_equal "50% (1/2)", progress.label
  end

  test "has no percentage with nothing left to count" do
    [ [], [ Item.new("cancelado", 3) ] ].each do |items|
      progress = Progress.of(items)

      assert_nil progress.pct
      assert_not progress.complete?
      assert_equal "—", progress.label
    end
  end

  # Python's round(): half to even.
  test "rounds the percentage half to even" do
    assert_equal 12, Progress.of([ Item.new("feito", 1), Item.new("nao-iniciado", 7) ]).pct
    assert_equal 38, Progress.of([ Item.new("feito", 3), Item.new("nao-iniciado", 5) ]).pct
    assert_equal 100, Progress.of([ Item.new("feito", 4), Item.new("cancelado", 1) ]).pct
  end

  test "is complete when every deliverable counted is done" do
    assert Progress.of([ Item.new("feito", 2), Item.new("cancelado", 1) ]).complete?
    assert_not Progress.of([ Item.new("feito", 2), Item.new("em-andamento", 1) ]).complete?
  end

  test "computes the bakery's projects and goals from their deliverables" do
    assert_equal "25% (1/3), peso 2/8", projects(:reforma).progress.label
    assert_equal "40% (1/2), peso 2/5", projects(:cardapio_natal).progress.label
    assert_equal "0% (0/2), peso 0/4", projects(:acordos).progress.label
    assert_equal "—", projects(:ponto_novo).progress.label
    assert_equal "31% (2/5), peso 4/13", goals(:sem_sustos).progress.label
  end
end
