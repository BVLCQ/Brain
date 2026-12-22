require "application_system_test_case"

# The axe audit's settle contract (review-pitfalls.md #40, #22): the audit waits for Turbo's `aria-busy` on <html> to
# clear and, in return, drops only the finding of a flag that passed through while it ran. So a flag that never clears
# must still fail — the strict face this test holds, against the audit itself, not just the axe run.
class AxeSettleTest < ApplicationSystemTestCase
  test "fails while Turbo's busy flag is stuck on the page" do
    visit dev_session_path
    assert_selector "h1", text: "Início"
    page.execute_script("document.documentElement.setAttribute('aria-busy', 'true')")

    error = assert_raises(Minitest::Assertion) { assert_no_axe_violations }
    assert_match(/html\[aria-busy\]/, error.message)
  end
end
