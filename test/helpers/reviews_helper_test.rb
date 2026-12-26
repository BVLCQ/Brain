require "test_helper"

# Revisão's words and paths (E-09): an item's kind and age, where it opens, and the queue filtered by kind.
class ReviewsHelperTest < ActionView::TestCase
  include TaskTestHelper

  test "opens a proposal or a question at its page, and a duplicate pair in Revisão under the chosen filter" do
    proposal, question = proposals(:reestimar_forno_novo).review_item, questions(:empreiteiro).review_item
    pair = ReviewQueue::Item.new(kind: "dupe", code: "DUPE:TASK-0001:TASK-0901", title: "", why: nil, effect: nil, prov: nil, source: nil,
      occurred_on: nil, batch_acceptable: false, door: false, record: nil)

    assert_equal [ "/revisao/PROP-0901", "/revisao/ASK-0901" ], [ review_item_path(proposal), review_item_path(question) ]
    assert_equal "/revisao?item=DUPE%3ATASK-0001%3ATASK-0901&tipo=duplicadas", review_item_path(pair, filter: "duplicadas")
    assert_equal "/revisao?item=ASK-0901", review_open_path(question, filter: nil)
  end

  test "filters the queue by a kind's word, or not at all" do
    assert_equal [ "/revisao", "/revisao?tipo=perguntas", "/revisao?tipo=duplicadas" ], [ nil, "ask", "dupe" ].map { review_filter_path(it) }
  end

  test "colours the kind chip: a door in info, a question in warning, the rest plain" do
    items = [ proposals(:atalho_publico), questions(:empreiteiro), proposals(:reestimar_forno_novo) ].map(&:review_item)

    assert_equal %w[ badge-info badge-warning badge-ghost ], items.map { review_kind_badge(it) }
  end

  test "words an item's kind, its age and the queue's line" do
    assert_equal "pergunta", review_kind(questions(:empreiteiro).review_item)
    assert_equal [ "hoje", "há 1 dia", "há 3 dias", nil ], [ 0, 1, 3, nil ].map { review_age(it) }
    assert_equal "1 item espera uma decisão sua. O agente só propõe e pergunta; nunca aprova.", reviews_purpose(1)
    assert_equal "O único lugar de decisões: propostas, perguntas, duplicatas e envios.", reviews_purpose(0)
  end
end
