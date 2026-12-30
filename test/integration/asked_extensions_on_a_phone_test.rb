require "test_helper"
require "support/phone_door"
require "support/curious_extension"

# The same of a page a phone opens (AskedExtensionsTest): the extension's voice is its own, and the Core's helpers still draw it for a phone.
class AskedExtensionsOnAPhoneTest < ActionDispatch::IntegrationTest
  include PhoneDoor
  include CuriousExtension # after the door's, whose registry it takes the place of

  # Each page, and what it asks.
  PAGES = { "/curioso" => %w[ page page_template review ], "/planejamento/GOAL-91?aba=curioso" => %w[ tab tab_template review ], "/" => %w[ block block_template review ] }.freeze

  test "draws for a phone what it draws for a phone, in the extension's own voice" do
    open_way
    secret, = authorized

    PAGES.each do |address, places|
      Curioso::Hand.clear
      answer = door("GET", address, cookie: secret)
      assert_equal 200, answer.status, address
      drawn = Curioso::Hand.tries.select { it.place.end_with?("_template") }
      assert_asked places
      assert_equal [ %w[ owner phone ] ], drawn.map { it.current.values_at(:presence, :via) }.uniq, "the Core's helpers leave out what a phone may not press"
    end
  end
end
