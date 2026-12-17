require "test_helper"

# The CLI's exit code follows `error.code` (spec/03 §2, F-06, P4-02): every code Brain's catalog of errors has takes the
# exit code spec/03 gives it, and the CLI knows no code beyond those and its own.
class Brain::Cli::FailureTest < ActiveSupport::TestCase
  Failure = Brain::Cli::Failure

  test "maps every error code Brain has to the exit code spec/03 gives it" do
    Brain::Error::CODES.each do |code, error|
      assert_equal error.exit_code, Failure.exit_code_for(code), code
    end
  end

  test "knows no code beyond Brain's and its own, and its own never collide with F-06's" do
    assert_equal Brain::Error::CODES.keys.sort, (Failure::EXIT_CODES.keys - Failure::OWN_CODES).sort
    assert_empty Failure::OWN_CODES & Brain::Error::CODES.keys
    assert_empty Failure::OWN_CODES.map { Failure.exit_code_for(it) } & Brain::Error::CODES.values.map(&:exit_code).uniq - [ 1 ],
      "a CLI code shares an exit code with an F-06 refusal"
  end

  test "gives who-to-be, not reached, not the envelope and not there yet their own exit codes" do
    assert_equal [ 5, 5, 6, 7, 8 ], %w[ unauthorized insecure_credentials unreachable unexpected unavailable ].map { Failure.exit_code_for(it) }
  end

  test "fails a code it does not know, a newer Brain's, with exit 1" do
    assert_equal 1, Failure.exit_code_for("codigo_novo")
    assert_equal 1, Failure.exit_code_for(nil)
  end

  test "prints itself in the envelope's shape" do
    assert_equal({ "ok" => false, "error" => { "code" => "unreachable", "message" => "fora" } }, Failure.new(:unreachable, "fora").to_envelope)
    assert_equal 6, Failure.new(:unreachable, "fora").exit_code
  end
end
