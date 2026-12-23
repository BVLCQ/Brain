require "test_helper"
require_relative "../support/one_press"

# A new view with a control that acts says whether somebody else's text stands beside it (OnePress, #72).
class OnePressTest < ActiveSupport::TestCase
  ACTS = /button_to|form_with|type: :submit/

  test "decides about every view with a control that acts" do
    views = Dir.chdir(Rails.root) { Dir["{app,extensions/*/app}/views/**/*.erb"] }.select { Rails.root.join(it).read.match?(ACTS) }
      .map { it.sub(%r{\A.*?app/views/}, "").delete_suffix(".html.erb") }
    # A proposal's page has the open item's controls (reviews/_actions) and its own fields under them.
    decided = OnePress::MARKED - [ "proposals/show" ] + OnePress::PLAIN.values.flatten

    assert_empty decided.tally.select { |_, times| times > 1 }
    assert_empty (views - decided) + (decided - views), "say in test/support/one_press.rb whether somebody else's text is beside its control, and mark it with `theirs`"
  end
end
