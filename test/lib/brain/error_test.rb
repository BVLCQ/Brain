require "test_helper"

class Brain::ErrorTest < ActiveSupport::TestCase
  # spec/03 §2: every F-06 code with its HTTP status and CLI exit code.
  CONTRACT = {
    "usage" => [ 400, 1 ],
    "ambiguous" => [ 409, 2 ],
    "duplicate_suspected" => [ 409, 2 ],
    "not_found" => [ 404, 3 ],
    "validation" => [ 422, 4 ],
    "forbidden_presence" => [ 403, 4 ],
    "gate_required" => [ 403, 4 ],
    "door_closed" => [ 403, 4 ],
    "too_many_requests" => [ 429, 9 ]
  }

  test "has exactly the F-06 codes" do
    assert_equal CONTRACT.keys.sort, Brain::Error::CODES.keys.sort
  end

  test "maps each code to its HTTP status and CLI exit code" do
    CONTRACT.each do |code, (status, exit_code)|
      error = Brain::Error.for(code).new

      assert_kind_of Brain::Error, error
      assert_equal code, error.code
      assert_equal status, error.status, code
      assert_equal exit_code, error.exit_code, code
    end
  end

  test "refuses an unknown code" do
    assert_raises(KeyError) { Brain::Error.for("teapot") }
  end

  test "gives every code a PT-BR default message without a command line" do
    CONTRACT.each_key do |code|
      message = Brain::Error.for(code).new.message

      assert message.present?, code
      assert_no_match(/translation missing|--|brain /i, message)
    end
    assert_equal "não consta", Brain::Error::NotFound.new.message
  end

  test "keeps the given message and the extra fields of the envelope" do
    error = Brain::Error::Ambiguous.new("marina é ambíguo", candidates: %w[ marina-demo marina-2 ])

    assert_equal "marina é ambíguo", error.message
    assert_equal({ code: "ambiguous", message: "marina é ambíguo", candidates: %w[ marina-demo marina-2 ] }, error.to_h)
  end

  test "leaves empty extra fields out of the envelope" do
    error = Brain::Error::GateRequired.new(review_url: "http://127.0.0.1:3000/revisao/PROP-0031", review_code: nil)

    assert_equal %i[ code message review_url ], error.to_h.keys
  end

  test "rescues as a Brain::Error and as a StandardError" do
    assert_raises(Brain::Error) { raise Brain::Error::DoorClosed }
    assert_raises(StandardError) { raise Brain::Error::Usage.new(field: "code") }
  end
end
