require "test_helper"

# What the owner decided about his focus plan with his own hand, and the commands that would take it back (OwnerWordMatrix,
# ADR-0032 item 8). Working a plan out decides nothing: the model does it.
class OwnerWordFocusTest < ActionDispatch::IntegrationTest
  include OwnerWordMatrix, MachineZone, TaskTestHelper

  setup do
    acting_as(:owner) { Extension.turn_on("focus") }
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
  end

  MOVED = -> { by_agent { Focus::Plan.make }.then { it.move(3, seal: it.digest, starts_at: Current.zone.parse("2026-12-15 11:00"), ends_at: Current.zone.parse("2026-12-15 12:00")) } }
  TAKEN_OUT = -> { by_agent { Focus::Plan.make }.then { it.take_out(3, seal: it.digest) } }

  holds_his_word({
    "focus.plan" => { "a block he moved" => [ MOVED, {} ], "a block he took out" => [ TAKEN_OUT, {} ] }
  }, acts: %w[ Focus::Plan ], no_word: {
    "focus_planned" => "the model's sum, which he only asked for", "focus_withdrawn" => "a plan he undid leaves none, and another is a sum that goes nowhere",
    "focus_sent" => "only his yes sends, each time", "focus_cleared" => "the same",
    "focus_removed" => "Auto-sync's, and he never said it: his undo puts the block back", "focus_put_back" => "his click, and no round takes that block out again"
  })
end
