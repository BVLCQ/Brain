require "test_helper"

class Phone::PressedTest < ActiveSupport::TestCase
  setup do
    @phone, @other = Device.new { it.id = 1 }, Device.new { it.id = 2 }
    @done = Concurrent::AtomicFixnum.new
    Phone::Pressed.forget
  end

  teardown { Phone::Pressed.forget }

  test "does a press once, and answers it again where it led" do
    assert_equal [ "/tarefas", "/tarefas" ], [ press, press("/outra") ]
    assert_equal 1, @done.value

    press(from: @other)
    press(as: "another")
    assert_equal 3, @done.value, "another phone's, and another press"
  end

  test "does again what came to nothing, by an answer or by an error" do
    assert_nil press(nil)
    assert_raises(RuntimeError) { Phone::Pressed.once(@phone, "press") { raise "cut" } }
    assert_equal "/tarefas", press
  end

  test "a second that comes while Brain is at the first waits for it, and does nothing itself" do
    entered, go = Concurrent::Event.new, Concurrent::Event.new
    first = Thread.new { Phone::Pressed.once(@phone, "press") { entered.set && go.wait(5) && "/tarefas" } }
    entered.wait(5)
    second = Thread.new { press("/outra") }
    sleep 0.05 until second.stop?
    go.set
    assert_equal [ "/tarefas", "/tarefas", 0 ], [ first.value, second.value, @done.value ]
  end

  test "forgets after ten minutes, and keeps no more than the last hundred" do
    press
    travel(9.minutes) { press }
    assert_equal 1, @done.value
    travel(11.minutes) { press }
    assert_equal 2, @done.value

    Phone::Pressed.forget
    102.times { press(as: it.to_s) }
    before = @done.value
    press(as: "101")
    assert_equal before, @done.value
    press(as: "0")
    assert_equal before + 1, @done.value
  end

  private
    def press(led = "/tarefas", from: @phone, as: "press") = Phone::Pressed.once(from, as) { @done.increment && led }
end
