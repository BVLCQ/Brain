require "test_helper"

# What an answer with no part says (spec/05 §4, K-04): "Não consta" is said only by a Brain that looked.
class Memory::RecallTest < ActiveSupport::TestCase
  # The states in which a leg has nothing more to say: it ran and found nothing, the owner turned the memory off, or the knowledge
  # bank had nothing to confirm it, which its sentence says. A state added to the list is one that could not look, until it is
  # put here.
  LOOKED = %w[ empty off unconfirmed ].freeze

  test "says Não consta only when every leg that was to be asked ran, in every combination of their states" do
    states = Memory::Recall::STATES - %w[ answered unread ]
    combinations = %w[ empty unread ].product(states, states)
    assert_equal 2 * 8 * 8, combinations.size

    combinations.each do |legs|
      recall = Memory::Recall.new(parts: [], legs: Memory::Recall::LEGS.zip(legs).to_h, question: nil)
      said = [ I18n.t("memory.recall.#{recall.no_answer}", raise: true), I18n.t("conversations.answer.#{recall.no_answer}", raise: true) ]

      assert_equal [ (legs - LOOKED).empty? ] * 2, said.map { it.match?(/\ANão consta/) }, "#{legs.inspect}: #{said.first}"
      assert I18n.exists?("conversations.answer.details.#{recall.no_answer}"), recall.no_answer
    end
  end

  test "names why, the records first, then a bank out of reach" do
    { %w[ unread unavailable unconfirmed ] => "unread", %w[ empty unavailable unconfirmed ] => "unreached", %w[ empty empty unavailable ] => "unreached",
      %w[ empty skipped skipped ] => "short", %w[ empty empty unconfirmed ] => "unconfirmed", %w[ empty empty empty ] => "none",
      %w[ empty off off ] => "none" }.each do |legs, name|
      assert_equal name, Memory::Recall.no_answer(Memory::Recall::LEGS.zip(legs).to_h), legs.inspect
    end
    assert_equal "none", Memory::Recall.no_answer({}), "a turn kept with no legs"
  end
end
